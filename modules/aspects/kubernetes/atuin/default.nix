# Atuin's sync server, LAN only; the clients encrypt the history.
{ lib, ... }:
let
  name = "atuin";
  labels."app.kubernetes.io/name" = name;
  port = 8888;
  # The image's `atuin` user.
  uid = 1000;
  # renovate: datasource=docker depName=ghcr.io/atuinsh/atuin
  tag = "18.26.0@sha256:0128a6ea36b3d21d10f0fa4c831b57520461d03565ed7eab8a9558bb67877e0f";
  probe = {
    path = "/healthz";
    port = "http";
  };
in
{
  den.aspects.kubernetes.atuin.k8s-manifests =
    { cluster, ... }:
    {
      applications.${name} = {
        namespace = name;
        flux.dependsOn = [ "kopiur-config" ];

        resources = cluster.methods.mkKopiurBackup { inherit name uid; } // {
          ciliumNetworkPolicies.${name} =
            with cluster.methods.netpol;
            mkPolicy labels {
              ingress = [ (gatewayIngress port) ];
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
                  image = "ghcr.io/atuinsh/atuin:${tag}";
                  args = [ "start" ];
                  env = lib.mapAttrs (_: value: { inherit value; }) {
                    ATUIN_HOST = "0.0.0.0";
                    ATUIN_PORT = toString port;
                    ATUIN_DB_URI = "sqlite:///config/atuin.db";
                    # Accounts are made with `atuin register`; history is end-to-end encrypted.
                    ATUIN_OPEN_REGISTRATION = "true";
                    RUST_LOG = "atuin_server=info";
                    NO_COLOR = "1";
                  };
                  ports.http.containerPort = port;
                  livenessProbe.httpGet = probe;
                  readinessProbe.httpGet = probe;
                  securityContext = {
                    allowPrivilegeEscalation = false;
                    readOnlyRootFilesystem = true;
                    capabilities.drop = [ "ALL" ];
                  };
                  resources = {
                    requests = {
                      cpu = "10m";
                      memory = "32Mi";
                    };
                    limits.memory = "256Mi";
                  };
                  # Also where it writes its default server.toml on first start.
                  volumeMounts."/config".name = "config";
                };
                volumes.config.persistentVolumeClaim.claimName = name;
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
            hostnames = [ (cluster.methods.mkAppHostname name) ];
            rules = [ { backendRefs = [ { inherit name port; } ]; } ];
          };
        };
      };
    };
}
