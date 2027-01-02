# OpenHands Agent Canvas: vendor-agnostic coding agents, reachable from the Trusted VLAN only.
# Single tenant with no isolation between agents, so the network policy and the
# read-only RBAC are the boundary.
{ config, lib, ... }:
let
  name = "agent-canvas";
  labels."app.kubernetes.io/name" = name;
  port = 8000;
  uid = 10001;
  # renovate: datasource=docker depName=ghcr.io/openhands/agent-canvas
  tag = "1.60.1@sha256:c11e9c29b6cd1a0340866a0f561f1d591edd4948da895e1d7871fc38ef901e82";

  home = "/home/openhands";
  # The chart's defaults, restated because a Helm list replaces them, plus the CLI login dirs.
  mounts =
    {
      ".openhands" = "openhands";
      workspace = "workspace";
      ".claude" = "claude";
      ".codex" = "codex";
      ".gemini" = "gemini";
      ".pi" = "pi";
      ".local/share/opencode" = "opencode";
    }
    |> lib.mapAttrsToList (
      dir: subPath: {
        mountPath = "${home}/${dir}";
        inherit subPath;
      }
    );

  # Any port on public addresses: HTTPS, git over SSH, ...
  publicEgress.toCIDRSet = [
    {
      cidr = "0.0.0.0/0";
      except = [
        "10.0.0.0/8"
        "172.16.0.0/12"
        "192.168.0.0/16"
        "100.64.0.0/10"
      ];
    }
  ];

  agentIngress = port: {
    fromEndpoints = [
      {
        matchLabels = labels // {
          "k8s:io.kubernetes.pod.namespace" = name;
        };
      }
    ];
    toPorts = [
      {
        ports = [
          {
            port = toString port;
            protocol = "TCP";
          }
        ];
      }
    ];
  };
in
{
  den.aspects.kubernetes.agent-canvas.k8s-manifests =
    {
      cluster,
      pkgs,
      ...
    }:
    let
      hostname = cluster.methods.mkAppHostname name;
      # The backend chart is in no registry; only the GitHub release carries it.
      src = pkgs.fetchFromGitHub {
        owner = "OpenHands";
        repo = "OpenHands";
        # renovate: datasource=github-releases depName=OpenHands/OpenHands
        rev = "v1.60.1";
        hash = "sha256-9Ypp/dXEyJHo8I7rZmUHPBIaAdHN2QeEV/NTFWXrQ7U=";
        sparseCheckout = [ "helm/agent-canvas" ];
      };
    in
    {
      applications.${name} = {
        namespace = name;
        flux.dependsOn = [ "kopiur-config" ];

        imports = [
          (cluster.methods.mkOidcAuth {
            inherit name hostname;
            httpRouteName = name;
            group = "admins";
          })
        ];

        helm.releases.${name} = {
          chart = "${src}/helm/agent-canvas";
          values = {
            rbac.enabled = false;
            image.tag = tag;
            persistence = {
              enabled = true;
              existingClaim = name;
              inherit mounts;
            };
            # Puts Claude Code's .claude.json on the volume too.
            config.extraEnv = [
              {
                name = "CLAUDE_CONFIG_DIR";
                value = "${home}/.claude";
              }
            ];
            podSecurityContext = {
              runAsNonRoot = true;
              runAsUser = uid;
              runAsGroup = uid;
              fsGroup = uid;
              fsGroupChangePolicy = "OnRootMismatch";
              seccompProfile.type = "RuntimeDefault";
            };
            # The root filesystem stays writable: agents install tools at runtime.
            securityContext = {
              allowPrivilegeEscalation = false;
              capabilities.drop = [ "ALL" ];
            };
            resources = {
              requests = {
                cpu = "500m";
                memory = "1Gi";
              };
              limits = {
                cpu = null;
                memory = "4Gi";
              };
            };
          };
        };

        # The volume, and so its backups, hold the CLI logins.
        resources =
          cluster.methods.mkKopiurBackup {
            inherit name uid;
            storage = "20Gi";
          }
          // {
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
              rules = [
                {
                  backendRefs = [ { inherit name port; } ];
                  # WebSockets outlast Envoy's 15s default.
                  timeouts.request = "0s";
                }
              ];
            };

            # Merges into the OIDC SecurityPolicy.
            securityPolicies.${name}.spec.authorization = {
              defaultAction = "Deny";
              rules = [
                {
                  name = "trusted-vlan";
                  action = "Allow";
                  principal.clientCIDRs = [ config.den.fleet.networks.Trusted.cidr ];
                }
              ];
            };

            # Read access to everything but Secrets and cluster-scoped objects.
            clusterRoleBindings."${name}-view" = {
              roleRef = {
                apiGroup = "rbac.authorization.k8s.io";
                kind = "ClusterRole";
                name = "view";
              };
              subjects = [
                {
                  kind = "ServiceAccount";
                  inherit name;
                  namespace = name;
                }
              ];
            };

            ciliumNetworkPolicies.${name} =
              with cluster.methods.netpol;
              let
                mcp = namespace: app: port: {
                  toEndpoints = [
                    {
                      matchLabels = {
                        "app.kubernetes.io/name" = app;
                        "k8s:io.kubernetes.pod.namespace" = namespace;
                      };
                    }
                  ];
                  toPorts = tcp [ port ];
                };
              in
              mkPolicy labels {
                ingress = [ (gatewayIngress port) ];
                egress = [
                  apiserverEgress
                  publicEgress
                  (mcp "flux-system" "flux-operator-mcp" 9090)
                  (mcp "monitoring" "mcp-victoriametrics" 8080)
                  (mcp "monitoring" "mcp-victorialogs" 8080)
                ];
              };
          };
      };

      # The agents reach the read-only MCP servers directly, past their Kanidm JWT check.
      applications.flux-operator-mcp.resources.ciliumNetworkPolicies.flux-operator-mcp.spec.ingress = [
        (agentIngress 9090)
      ];
      applications.victoria-metrics.resources.ciliumNetworkPolicies.mcp-victoriametrics.spec.ingress = [
        (agentIngress 8080)
      ];
      applications.victoria-logs.resources.ciliumNetworkPolicies.mcp-victorialogs.spec.ingress = [
        (agentIngress 8080)
      ];
    };
}
