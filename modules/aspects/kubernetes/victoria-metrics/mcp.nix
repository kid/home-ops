# VictoriaMetrics and VictoriaLogs MCP servers, and the cluster's public `mcp`
# Kanidm client every MCP server's tokens come from.
_: {
  den.aspects.kubernetes.victoria-metrics-mcp.k8s-manifests =
    {
      cluster,
      lib,
      ...
    }:
    let
      inherit (cluster.methods) kanidm mcp;
      port = 8080;
      appId = 1000;

      servers = {
        mcp-victoriametrics = {
          host = "metrics";
          # renovate: datasource=docker depName=ghcr.io/victoriametrics/mcp-victoriametrics
          tag = "v1.22.0@sha256:d304060eaf2e104e6c90e6b68c71a0cac668b7c6aa9fedaa5b35023eaabbaa99";
          env = {
            VM_INSTANCE_ENTRYPOINT = "http://vmsingle-victoria-metrics.monitoring.svc:8428";
            VM_INSTANCE_TYPE = "single";
            # Upstream's defaults plus documentation, whose index needs ~512 MiB.
            MCP_DISABLED_TOOLS = "export,flags,metric_relabel_debug,downsampling_filters_debug,retention_filters_debug,test_rules,documentation";
          };
          backend = {
            name = "vmsingle";
            port = 8428;
          };
        };
        mcp-victorialogs = {
          host = "logs";
          # renovate: datasource=docker depName=ghcr.io/victoriametrics/mcp-victorialogs
          tag = "v1.11.0@sha256:0b3acd058159adc196ace66b2168895d4fbe6cb2ed75bbad49799863ac4dc56e";
          env = {
            VL_INSTANCE_ENTRYPOINT = "http://vlsingle-victoria-metrics.monitoring.svc:9428";
            # Skips the docs resources, whose index outgrows the 128Mi limit.
            MCP_DISABLED_TOOLS = "documentation";
          };
          backend = {
            name = "vlsingle";
            port = 9428;
          };
        };
      };

      labels = name: { "app.kubernetes.io/name" = name; };

      perServer = f: lib.concatMapAttrs f servers;
    in
    {
      # Public through the tunnel; the UI stays behind OIDC and /mcp behind the JWT check.
      applications.envoy-gateway.resources.httpRoutes = perServer (
        _: server: {
          "${server.host}-public" = cluster.methods.mkGatewayTunnelRoute (
            cluster.methods.mkAppHostname server.host
          );
        }
      );

      applications.victoria-metrics = {
        flux.dependsOn = [ "kaniop" ];
        imports = [
          (
            servers
            |> lib.mapAttrs (
              _: server: {
                hostname = cluster.methods.mkAppHostname server.host;
                inherit port;
                route = "${server.backend.name}-victoria-metrics";
              }
            )
            |> mcp.mkAuth
          )
        ];

        resources = {
          ciliumNetworkPolicies =
            with cluster.methods.netpol;
            perServer (
              name: server: {
                ${name} = mkPolicy (labels name) {
                  ingress = [ (gatewayIngress port) ];
                  egress = [ (toPods (labels server.backend.name) [ server.backend.port ]) ];
                };
              }
            );

          deployments = perServer (
            name: server: {
              ${name}.spec = {
                replicas = 1;
                selector.matchLabels = labels name;
                template = {
                  metadata.labels = labels name;
                  spec = {
                    automountServiceAccountToken = false;
                    securityContext = {
                      runAsNonRoot = true;
                      runAsUser = appId;
                      runAsGroup = appId;
                      seccompProfile.type = "RuntimeDefault";
                    };
                    containers.${name} = {
                      image = "ghcr.io/victoriametrics/${name}:${server.tag}";
                      env = lib.mapAttrs (_: value: { inherit value; }) (
                        server.env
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
            }
          );

          services = perServer (
            name: _: {
              ${name}.spec = {
                selector = labels name;
                ports.http = {
                  inherit port;
                  targetPort = "http";
                };
              };
            }
          );

          kanidmOAuth2Clients.${mcp.clientId}.spec = {
            kanidmRef = kanidm.ref;
            displayname = "MCP servers";
            public = true;
            allowLocalhostRedirect = true;
            origin = "http://localhost:${toString mcp.callbackPort}";
            redirectUrl = [ "http://localhost:${toString mcp.callbackPort}/callback" ];
            # Kanidm's 16h default ends a login after a night without a refresh.
            refreshTokenExpiry = 7 * 24 * 3600;
            scopeMap = [
              {
                group = "admins";
                inherit (mcp) scopes;
              }
            ];
          };
        };
      };
    };
}
