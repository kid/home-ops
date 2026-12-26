# The VictoriaMetrics MCP server, and the cluster's public `mcp` Kanidm client
# every MCP server's tokens come from.
_: {
  den.aspects.kubernetes.monitoring.victoria-metrics.mcp.k8s-manifests =
    { cluster, lib, ... }:
    let
      inherit (cluster.methods) kanidm mcp;
    in
    {
      imports = [
        (import ../_mcp-server.nix {
          inherit cluster lib;
          app = "victoria-metrics";
          name = "mcp-victoriametrics";
          host = "metrics";
          # renovate: datasource=docker depName=ghcr.io/victoriametrics/mcp-victoriametrics
          tag = "v1.23.0@sha256:b3a829204e7e3e900b8c10adff8d956598ecced54d13ceb5a109638c046348cc";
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
        })
      ];

      applications.victoria-metrics.resources.kanidmOAuth2Clients.${mcp.clientId}.spec = {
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
}
