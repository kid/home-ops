# Zigbee2MQTT over the UZG-01's TCP coordinator. Never run two: the second drops every device.
{ config, lib, ... }:
let
  name = "zigbee2mqtt";
  namespace = "home-assistant";
  labels."app.kubernetes.io/name" = name;
  port = 8080;
  uid = 1000;
  # renovate: datasource=docker depName=ghcr.io/koenkk/zigbee2mqtt
  tag = "2.14.4@sha256:c8148d9f81561af71078b4d74515911748366c32ca6e8a722923b6d2e53ec76a";
  coordinator = config.den.devices.uzg-01.address;
  # esphome/uzg-01.yaml's uart_tcp port.
  coordinatorPort = 6638;
  mqttPort = 8883;
  caDir = "/etc/cluster-ca";
in
{
  den.aspects.kubernetes.home-assistant.zigbee2mqtt.firewall = { cluster, ... }: [
    {
      inherit (cluster) network;
      forward = [
        {
          action = "accept";
          dst_address = coordinator;
          dst_port = coordinatorPort;
          protocol = "tcp";
          comment = "Allow Zigbee2MQTT on K3s to reach the UZG-01 coordinator";
        }
      ];
    }
  ];

  den.aspects.kubernetes.home-assistant.zigbee2mqtt.k8s-manifests =
    { cluster, ... }:
    let
      hostname = cluster.methods.mkAppHostname name;
    in
    {
      applications.zigbee2mqtt = {
        inherit namespace;
        flux.dependsOn = [
          "kopiur-config"
          "mosquitto"
        ];

        imports = [
          (cluster.methods.mkOidcAuth {
            inherit name hostname;
            httpRouteName = name;
            group = "admins";
          })
        ];

        resources =
          cluster.methods.mkKopiurBackup {
            inherit name uid;
          }
          // {
            ciliumNetworkPolicies.${name} =
              with cluster.methods.netpol;
              mkPolicy labels {
                ingress = [ (gatewayIngress port) ];
                egress = [
                  (toPods { "app.kubernetes.io/name" = "mosquitto"; } [ mqttPort ])
                  {
                    toCIDR = [ "${coordinator}/32" ];
                    toPorts = tcp [ coordinatorPort ];
                  }
                  (worldEgress [ 443 ])
                ];
              };

            deployments.${name}.spec = {
              strategy.type = "Recreate";
              selector.matchLabels = labels;
              template = {
                metadata = { inherit labels; };
                spec = {
                  automountServiceAccountToken = false;
                  securityContext = {
                    runAsNonRoot = true;
                    runAsUser = uid;
                    runAsGroup = uid;
                    fsGroup = uid;
                    fsGroupChangePolicy = "OnRootMismatch";
                    seccompProfile.type = "RuntimeDefault";
                  };
                  containers.${name} = {
                    image = "ghcr.io/koenkk/zigbee2mqtt:${tag}";
                    env =
                      lib.mapAttrs (_: value: { inherit value; }) {
                        ZIGBEE2MQTT_CONFIG_MQTT_SERVER = "mqtts://mosquitto.${namespace}.svc:${toString mqttPort}";
                        ZIGBEE2MQTT_CONFIG_MQTT_USER = name;
                        ZIGBEE2MQTT_CONFIG_MQTT_CA = "${caDir}/ca.crt";
                        ZIGBEE2MQTT_CONFIG_SERIAL_PORT = "tcp://${coordinator}:${toString coordinatorPort}";
                        ZIGBEE2MQTT_CONFIG_SERIAL_ADAPTER = "zstack";
                        ZIGBEE2MQTT_CONFIG_FRONTEND_ENABLED = "true";
                        ZIGBEE2MQTT_CONFIG_FRONTEND_PORT = toString port;
                        ZIGBEE2MQTT_CONFIG_FRONTEND_URL = "https://${hostname}";
                        ZIGBEE2MQTT_CONFIG_HOMEASSISTANT_ENABLED = "true";
                        ZIGBEE2MQTT_CONFIG_ADVANCED_LOG_OUTPUT = ''["console"]'';
                        ZIGBEE2MQTT_CONFIG_ADVANCED_LOG_CONSOLE_JSON = "true";
                      }
                      // {
                        ZIGBEE2MQTT_CONFIG_MQTT_PASSWORD.valueFrom.secretKeyRef = {
                          name = "mosquitto-${name}";
                          key = "password";
                        };
                      };
                    ports.http.containerPort = port;
                    # The frontend serves only once the coordinator and MQTT are up.
                    startupProbe = {
                      httpGet = {
                        path = "/";
                        port = "http";
                      };
                      failureThreshold = 30;
                    };
                    livenessProbe.httpGet = {
                      path = "/";
                      port = "http";
                    };
                    securityContext = {
                      allowPrivilegeEscalation = false;
                      readOnlyRootFilesystem = true;
                      capabilities.drop = [ "ALL" ];
                    };
                    resources = {
                      requests = {
                        # Below 250m it loses to Frigate and fails its liveness probe.
                        cpu = "250m";
                        memory = "192Mi";
                      };
                      limits.memory = "512Mi";
                    };
                    volumeMounts = {
                      "/app/data".name = "data";
                      ${caDir}.name = "cluster-ca";
                      "/tmp".name = "tmp";
                    };
                  };
                  volumes = {
                    data.persistentVolumeClaim.claimName = name;
                    cluster-ca.configMap.name = "cluster-ca";
                    tmp.emptyDir = { };
                  };
                };
              };
            };

            services.${name}.spec = {
              selector = labels;
              ports.http = {
                inherit port;
                targetPort = "http";
              };
            };

            httpRoutes.${name}.spec = {
              parentRefs = [
                {
                  group = "gateway.networking.k8s.io";
                  kind = "Gateway";
                  name = "apps";
                  namespace = "envoy-gateway-system";
                  sectionName = "https";
                }
              ];
              hostnames = [ hostname ];
              rules = [ { backendRefs = [ { inherit name port; } ]; } ];
            };
          };
      };
    };
}
