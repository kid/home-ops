# Home Assistant. Its trusted proxies (the pod CIDR) live in .storage/http.
{ config, lib, ... }:
let
  name = "home-assistant";
  namespace = "home-assistant";
  labels."app.kubernetes.io/name" = name;
  port = 8123;
  hostname = "ha.kidibox.net";
  uid = 65534;
  # renovate: datasource=docker depName=ghcr.io/home-operations/home-assistant
  tag = "2026.12.2@sha256:5eeac1a1a11e751d20d436400ecd34d7fd50f5e63db244129ae8501171276aa4";
  deviceNetworkNames = [
    "IotLocal"
    "IotInternet"
    "Trusted"
    "Guest"
  ];
  deviceNetworks = deviceNetworkNames |> map (n: config.den.fleet.networks.${n}.cidr);

  servicePort = {
    name = "http";
    inherit port;
    protocol = "TCP";
    # The tunnel only passes WebSocket upgrades to a Service port with a ws appProtocol.
    appProtocol = "kubernetes.io/ws";
  };
  backendRefs = [
    {
      group = "";
      kind = "Service";
      inherit name port;
      weight = 1;
    }
  ];
in
{
  # Its egress IP on the cluster's only node: k3s-prd-0 (.40) leaves through .41.
  den.clusters.prd.egressGateways.${name}.k3s-prd-0 = config.den.fleet.networks.K3s.methods.host 41;

  den.aspects.kubernetes.home-assistant.home-assistant.firewall =
    { cluster, ... }:
    [
      {
        inherit (cluster) network;
        forward =
          # Only HA's own egress IPs.
          lib.concatMap (
            n:
            lib.mapAttrsToList (node: address: {
              action = "accept";
              src_address = address;
              out_interface = n;
              comment = "Allow HomeAssistant on K3s (${node}) to reach its devices on ${n}";
            }) cluster.egressGateways.${name}
          ) deviceNetworkNames;
      }
    ];

  den.aspects.kubernetes.home-assistant.home-assistant.k8s-manifests =
    { cluster, ... }:
    {
      applications.cloudflare-tunnel-gateway.resources.ciliumNetworkPolicies.cloudflare-tunnel-home-assistant =
        with cluster.methods.netpol;
        mkPolicy { "app.kubernetes.io/name" = "cloudflare-tunnel-gateway-controller-proxy"; } {
          egress = [
            {
              toEndpoints = [
                {
                  matchLabels = labels // {
                    "k8s:io.kubernetes.pod.namespace" = namespace;
                  };
                }
              ];
              toPorts = tcp [ port ];
            }
          ];
        };

      applications.home-assistant = {
        inherit namespace;
        flux.dependsOn = [
          "kopiur-config"
          "cilium"
        ];

        resources =
          cluster.methods.mkKopiurBackup {
            inherit name uid;
            storage = "5Gi";
            ignore = [
              "/.venv"
              "/deps"
              "/.cache"
              # The snapshots are the backup.
              "/backups"
              "/tts"
              "/home-assistant.log*"
            ];
          }
          // {
            services.${name}.spec = {
              selector = labels;
              ports = [ servicePort ];
            };

            httpRoutes = {
              ${name} = {
                metadata.labels."home-ops.dev/public-dns" = "true";
                spec = {
                  parentRefs = [
                    {
                      group = "gateway.networking.k8s.io";
                      kind = "Gateway";
                      name = "cloudflare-tunnel";
                      namespace = "cloudflare-tunnel-system";
                      sectionName = "http";
                    }
                  ];
                  hostnames = [ hostname ];
                  rules = [ { inherit backendRefs; } ];
                };
              };
              # LAN route: the internal external-dns skips the public one.
              "${name}-internal".spec = {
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
                rules = [ { inherit backendRefs; } ];
              };
            };

            ciliumNetworkPolicies.${name} =
              with cluster.methods.netpol;
              mkPolicy labels {
                ingress = [
                  (tunnelIngress port)
                  (gatewayIngress port)
                  # rb5009's reply for offline devices; dropped, connections hang.
                  {
                    fromEntities = [ "world" ];
                    icmps = [
                      {
                        fields = [
                          {
                            type = "DestinationUnreachable";
                            family = "IPv4";
                          }
                        ];
                      }
                    ];
                  }
                ];
                egress = [
                  (toPods { "app.kubernetes.io/name" = "mosquitto"; } [ 8883 ])
                  (toPods { "app.kubernetes.io/name" = "frigate"; } [
                    5000
                    8554
                  ])
                  gatewayEgress
                  { toCIDR = deviceNetworks; }
                  # A blocked cloud integration hangs HA's startup.
                  { toEntities = [ "world" ]; }
                ];
              };

            ciliumEgressGatewayPolicies = lib.mapAttrs' (
              node: address:
              let
                onNode.matchLabels."kubernetes.io/hostname" = node;
              in
              lib.nameValuePair "${name}-${node}" {
                spec = {
                  selectors = [
                    {
                      podSelector.matchLabels = labels // {
                        "io.kubernetes.pod.namespace" = namespace;
                      };
                      nodeSelector = onNode;
                    }
                  ];
                  destinationCIDRs = deviceNetworks;
                  egressGateway = {
                    nodeSelector = onNode;
                    egressIP = address;
                  };
                };
              }
            ) cluster.egressGateways.${name};

            deployments.${name}.spec = {
              strategy.type = "Recreate";
              selector.matchLabels = labels;
              template = {
                metadata = { inherit labels; };
                spec = {
                  automountServiceAccountToken = false;
                  # Its shutdown needs more than 30s to close the recorder's database.
                  terminationGracePeriodSeconds = 120;
                  securityContext = {
                    runAsNonRoot = true;
                    runAsUser = uid;
                    runAsGroup = uid;
                    fsGroup = uid;
                    fsGroupChangePolicy = "OnRootMismatch";
                    seccompProfile.type = "RuntimeDefault";
                  };
                  containers.${name} = {
                    image = "ghcr.io/home-operations/home-assistant:${tag}";
                    ports.http.containerPort = port;
                    # The entrypoint first rebuilds /config/.venv.
                    startupProbe = {
                      httpGet = {
                        path = "/manifest.json";
                        port = "http";
                      };
                      periodSeconds = 10;
                      failureThreshold = 60;
                    };
                    livenessProbe.httpGet = {
                      path = "/manifest.json";
                      port = "http";
                    };
                    securityContext = {
                      allowPrivilegeEscalation = false;
                      readOnlyRootFilesystem = true;
                      capabilities.drop = [ "ALL" ];
                    };
                    resources = {
                      requests = {
                        cpu = "500m";
                        memory = "1Gi";
                      };
                      limits.memory = "2Gi";
                    };
                    volumeMounts = {
                      "/config".name = "config";
                      "/tmp".name = "tmp";
                    };
                  };
                  volumes = {
                    config.persistentVolumeClaim.claimName = name;
                    tmp.emptyDir = { };
                  };
                };
              };
            };
          };
      };
    };
}
