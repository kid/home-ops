# Mosquitto MQTT broker: TLS only, one generated password per client.
{ lib, ... }:
let
  name = "mosquitto";
  namespace = "home-assistant";
  labels."app.kubernetes.io/name" = name;
  port = 8883;
  uid = 1883;
  # renovate: datasource=docker depName=docker.io/library/eclipse-mosquitto
  tag = "2.1.4-alpine@sha256:fa12172a051310efe5bcb7a6a11b77bd5faacb82cbacd7742aa758bf024fd8e4";
  image = "docker.io/library/eclipse-mosquitto:${tag}";
  tlsSecret = "${name}-tls";
  clients = [
    "home-assistant"
    "zigbee2mqtt"
    "frigate"
  ];
  passwordSecret = client: "${name}-${client}";
  # Matches the format of the passwords already in use.
  passwordSecrets = map (client: {
    item = passwordSecret client;
    field = "password";
    length = 32;
    upper = false;
    special = false;
    min_numeric = 10;
  }) clients;
  passwordFile = "/mosquitto/auth/passwords";

  securityContext = {
    allowPrivilegeEscalation = false;
    readOnlyRootFilesystem = true;
    capabilities.drop = [ "ALL" ];
  };
in
{
  den.aspects.kubernetes.home-assistant.mosquitto.generated-secrets = _: passwordSecrets;

  den.aspects.kubernetes.home-assistant.mosquitto.k8s-manifests =
    { cluster, ... }:
    {
      applications.mosquitto = {
        inherit namespace;
        flux.dependsOn = [
          "cert-manager"
          "external-secrets-config"
        ];

        resources = {
          certificates.${tlsSecret}.spec = {
            secretName = tlsSecret;
            dnsNames = [
              name
              "${name}.${namespace}"
              "${name}.${namespace}.svc"
              "${name}.${namespace}.svc.cluster.local"
            ];
            privateKey = {
              algorithm = "ECDSA";
              size = 256;
            };
            issuerRef = {
              name = "cluster-ca";
              kind = "ClusterIssuer";
              group = "cert-manager.io";
            };
          };

          # Clients keep them in their own settings, so never regenerate.
          externalSecrets =
            passwordSecrets
            |> map (s: lib.nameValuePair s.item { spec = cluster.methods.mkGeneratedSecret s; })
            |> lib.listToAttrs;

          configMaps.${name}.data."mosquitto.conf" = ''
            allow_anonymous false
            password_file ${passwordFile}
            persistence false
            log_dest stdout

            listener ${toString port}
            certfile /mosquitto/tls/tls.crt
            keyfile /mosquitto/tls/tls.key
          '';

          ciliumNetworkPolicies.${name} =
            with cluster.methods.netpol;
            mkPolicy labels {
              ingress = map (client: fromPods { "app.kubernetes.io/name" = client; } [ port ]) clients;
            };

          deployments.${name}.spec = {
            strategy.type = "Recreate";
            selector.matchLabels = labels;
            template = {
              metadata = { inherit labels; };
              spec = {
                automountServiceAccountToken = false;
                shareProcessNamespace = true;
                securityContext = {
                  runAsNonRoot = true;
                  runAsUser = uid;
                  runAsGroup = uid;
                  fsGroup = uid;
                  seccompProfile.type = "RuntimeDefault";
                };
                # Mosquitto only reads hashed passwords.
                initContainers.passwords = {
                  inherit image securityContext;
                  command = [
                    "sh"
                    "-euc"
                    ''
                      umask 077
                      : > ${passwordFile}
                      for client in ${lib.concatStringsSep " " clients}; do
                        mosquitto_passwd -b ${passwordFile} "$client" "$(cat /mosquitto/clients/$client/password)"
                      done
                    ''
                  ];
                  volumeMounts = {
                    "/mosquitto/auth".name = "auth";
                    "/tmp".name = "tmp";
                  }
                  // lib.genAttrs' clients (
                    client: lib.nameValuePair "/mosquitto/clients/${client}" { name = passwordSecret client; }
                  );
                };
                containers = {
                  ${name} = {
                    inherit image securityContext;
                    ports.mqtts.containerPort = port;
                    # No TCP probes: Mosquitto logs each non-TLS connection as an error.
                    resources = {
                      requests = {
                        cpu = "100m";
                        memory = "16Mi";
                      };
                      limits.memory = "128Mi";
                    };
                    volumeMounts = {
                      "/mosquitto/config".name = "config";
                      "/mosquitto/tls".name = "tls";
                      "/mosquitto/auth".name = "auth";
                    };
                  };
                  reloader = {
                    inherit image securityContext;
                    command = [
                      "sh"
                      "-c"
                      # busybox's pkill -x matches nothing here.
                      "while sleep 86400; do kill -HUP $(pidof mosquitto); done"
                    ];
                    resources = {
                      requests = {
                        cpu = "1m";
                        memory = "4Mi";
                      };
                      limits.memory = "16Mi";
                    };
                  };
                };
                volumes = {
                  config.configMap.name = name;
                  tls.secret.secretName = tlsSecret;
                  auth.emptyDir = { };
                  tmp.emptyDir = { };
                }
                // lib.genAttrs (map passwordSecret clients) (secret: {
                  secret.secretName = secret;
                });
              };
            };
          };

          services.${name}.spec = {
            selector = labels;
            ports.mqtts = {
              inherit port;
              targetPort = "mqtts";
            };
          };
        };
      };
    };
}
