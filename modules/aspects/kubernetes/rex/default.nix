# Kid's personal Rex server. Rex admits every TCP caller anonymously with full
# access (a shell as `rex`, with the machine user's GitHub token in its environment), and it
# has no OIDC, so the CiliumNetworkPolicy limiting ingress to the Trusted VLAN
# is its only gate.
{ config, ... }:
let
  name = "rex";
  labels."app.kubernetes.io/name" = name;
  port = 7297;
  uid = 12022;
  secret = "rex-github";
in
{
  den.aspects.kubernetes.rex.k8s-manifests =
    { cluster, images, ... }:
    {
      applications.${name} = {
        namespace = name;
        flux.dependsOn = [ "external-secrets-config" ];

        resources = {
          externalSecrets.${secret}.spec = {
            secretStoreRef = {
              name = "onepassword";
              kind = "ClusterSecretStore";
            };
            target.name = secret;
            data = [
              {
                secretKey = "token";
                remoteRef.key = "${secret}/credentials/token";
              }
            ];
          };

          # No backup.
          persistentVolumeClaims.${name}.spec = {
            storageClassName = cluster.storage.replicatedClass;
            accessModes = [ "ReadWriteOncePod" ];
            resources.requests.storage = "10Gi";
          };

          deployments.${name}.spec = {
            strategy.type = "Recreate";
            selector.matchLabels = labels;
            template = {
              metadata = { inherit labels; };
              spec = {
                automountServiceAccountToken = false;
                # The server saves its sessions on SIGTERM.
                terminationGracePeriodSeconds = 60;
                securityContext = {
                  runAsNonRoot = true;
                  runAsUser = uid;
                  runAsGroup = uid;
                  fsGroup = uid;
                  fsGroupChangePolicy = "OnRootMismatch";
                  seccompProfile.type = "RuntimeDefault";
                };
                containers.${name} = {
                  image = images.${name};
                  ports.${name}.containerPort = port;
                  env.GH_TOKEN.valueFrom.secretKeyRef = {
                    name = secret;
                    key = "token";
                  };
                  livenessProbe.tcpSocket.port = name;
                  readinessProbe.tcpSocket.port = name;
                  securityContext = {
                    allowPrivilegeEscalation = false;
                    capabilities.drop = [ "ALL" ];
                    # Single-user Nix writes /nix.
                    readOnlyRootFilesystem = false;
                  };
                  resources = {
                    requests = {
                      cpu = "250m";
                      memory = "1Gi";
                    };
                    limits.memory = "8Gi";
                  };
                  volumeMounts = {
                    # Rex state, ~/.config/rex, the checkout and the agent's home with its sessions.
                    "/home/rex".name = "home";
                    "/run/rex".name = "run";
                    "/tmp".name = "tmp";
                  };
                };
                volumes = {
                  home.persistentVolumeClaim.claimName = name;
                  run.emptyDir = { };
                  tmp.emptyDir = { };
                };
              };
            };
          };

          services.${name} = {
            metadata.annotations = cluster.methods.lbIpamAnnotations name // {
              "external-dns.alpha.kubernetes.io/hostname" = cluster.methods.mkAppHostname name;
            };
            spec = {
              type = "LoadBalancer";
              # Keeps the client's address for the policy below.
              externalTrafficPolicy = "Local";
              selector = labels;
              ports.${name} = {
                inherit port;
                targetPort = name;
              };
            };
          };

          ciliumNetworkPolicies.${name} =
            with cluster.methods.netpol;
            mkPolicy labels {
              ingress = [
                {
                  fromCIDR = [ config.den.fleet.networks.Trusted.cidr ];
                  toPorts = tcp [ port ];
                }
              ];
              egress = [ (worldEgress [ 443 ]) ];
            };
        };
      };
    };
}
