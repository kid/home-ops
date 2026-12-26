# The Flux Operator MCP server behind Kanidm JWT auth, with read-only RBAC.
_: {
  den.aspects.kubernetes.flux-system.flux.mcp.k8s-manifests =
    { charts, cluster, ... }:
    let
      name = "flux-operator-mcp";
      port = 9090;
    in
    {
      # Its rules join the web UI's route, so they live in that route's application.
      applications.flux-web.imports = [
        (cluster.methods.mcp.mkAuth {
          ${name} = {
            hostname = cluster.methods.mkAppHostname "flux";
            inherit port;
            route = "flux-web";
          };
        })
      ];

      applications.${name} = {
        namespace = "flux-system";

        helm.releases.${name} = {
          chart = charts.controlplaneio-fluxcd.flux-operator-mcp;
          values = {
            readonly = true;
            # The CiliumNetworkPolicy below replaces it.
            networkPolicy.create = false;
            rbac.create = false;
            resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "256Mi";
            };
          };
        };

        # Get, list and watch on everything; Secret values stay masked.
        resources.clusterRoleBindings.${name} = {
          roleRef = {
            apiGroup = "rbac.authorization.k8s.io";
            kind = "ClusterRole";
            name = "flux-web-user";
          };
          subjects = [
            {
              kind = "ServiceAccount";
              inherit name;
              namespace = "flux-system";
            }
          ];
        };

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          ${name} = mkPolicy { "app.kubernetes.io/name" = name; } {
            ingress = [ (gatewayIngress port) ];
            egress = [ apiserverEgress ];
          };
        };
      };
    };
}
