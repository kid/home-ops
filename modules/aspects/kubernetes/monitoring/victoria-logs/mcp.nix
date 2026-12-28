# The VictoriaLogs MCP server; its tokens come from the `mcp` Kanidm client
# (../victoria-metrics/mcp.nix).
_: {
  den.aspects.kubernetes.monitoring.victoria-logs.mcp.k8s-manifests =
    { cluster, lib, ... }:
    {
      imports = [
        (import ../_mcp-server.nix {
          inherit cluster lib;
          app = "victoria-logs";
          name = "mcp-victorialogs";
          host = "logs";
          # renovate: datasource=docker depName=ghcr.io/victoriametrics/mcp-victorialogs
          tag = "v1.12.0@sha256:ff1850217a3ce09f27a07497f1aea54306959f151c6020139368ec340d448fd8";
          env = {
            VL_INSTANCE_ENTRYPOINT = "http://vlsingle-victoria-metrics.monitoring.svc:9428";
            # Skips the docs resources, whose index outgrows the 128Mi limit.
            MCP_DISABLED_TOOLS = "documentation";
          };
          backend = {
            name = "vlsingle";
            port = 9428;
          };
        })
      ];
    };
}
