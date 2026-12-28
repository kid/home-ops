# A component's HTTPRoute on the apps Gateway, behind Kanidm. OIDC covers only
# the `app` rule: mcp.nix adds its own rules to the vmsingle and vlsingle routes.
{
  cluster,
  name,
  host,
  port,
}:
let
  route = "${name}-victoria-metrics";
  hostname = cluster.methods.mkAppHostname host;
in
{
  resources.httpRoutes.${route}.spec = {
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
        name = "app";
        matches = [
          {
            path = {
              type = "PathPrefix";
              value = "/";
            };
          }
        ];
        backendRefs = [
          {
            group = "";
            kind = "Service";
            name = route;
            inherit port;
            weight = 1;
          }
        ];
      }
    ];
  };

  imports = [
    (cluster.methods.mkOidcAuth {
      inherit name hostname;
      httpRouteName = route;
      sectionName = "app";
      group = "admins";
    })
  ];
}
