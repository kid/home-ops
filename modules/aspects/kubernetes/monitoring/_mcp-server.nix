# A VictoriaMetrics MCP server on one of the operator's stores, in that store's
# application: its /mcp rules join the store's route. Public through the
# tunnel; the UI stays behind OIDC and /mcp behind the `mcp` Kanidm client's
# JWTs (victoria-metrics/mcp.nix).
{
  cluster,
  lib,
  app,
  name,
  host,
  tag,
  env,
  backend,
}:
let
  port = 8080;
  appId = 1000;
  labels = {
    "app.kubernetes.io/name" = name;
  };
in
{
  applications.envoy-gateway.resources.httpRoutes."${host}-public" =
    cluster.methods.mkGatewayTunnelRoute (cluster.methods.mkAppHostname host);

  applications.${app} = {
    flux.dependsOn = [ "kaniop" ];
    imports = [
      (cluster.methods.mcp.mkAuth {
        ${name} = {
          hostname = cluster.methods.mkAppHostname host;
          inherit port;
          route = "${backend.name}-victoria-metrics";
        };
      })
    ];

    resources = {
      ciliumNetworkPolicies.${name} =
        with cluster.methods.netpol;
        mkPolicy labels {
          ingress = [ (gatewayIngress port) ];
          egress = [ (toPods { "app.kubernetes.io/name" = backend.name; } [ backend.port ]) ];
        };

      deployments.${name}.spec = {
        replicas = 1;
        selector.matchLabels = labels;
        template = {
          metadata.labels = labels;
          spec = {
            automountServiceAccountToken = false;
            securityContext = {
              runAsNonRoot = true;
              runAsUser = appId;
              runAsGroup = appId;
              seccompProfile.type = "RuntimeDefault";
            };
            containers.${name} = {
              image = "ghcr.io/victoriametrics/${name}:${tag}";
              env = lib.mapAttrs (_: value: { inherit value; }) (
                env
                // {
                  MCP_SERVER_MODE = "http";
                  MCP_LOG_FORMAT = "json";
                  MCP_LISTEN_ADDR = ":${toString port}";
                }
              );
              ports.http.containerPort = port;
              livenessProbe.httpGet = {
                path = "/health/liveness";
                port = "http";
              };
              readinessProbe.httpGet = {
                path = "/health/readiness";
                port = "http";
              };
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
                limits.memory = "128Mi";
              };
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
    };
  };
}
