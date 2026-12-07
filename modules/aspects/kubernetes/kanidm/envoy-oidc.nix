# Gates an app behind Kanidm with Envoy Gateway's native OIDC.
# Explicit endpoints: with discovery, Envoy serves 500s whenever Kanidm is down.
{ lib, ... }:
let
  mkOidcAuth =
    kanidm:
    {
      name,
      httpRouteName,
      sectionName ? null,
      hostname,
      group,
    }:
    let
      origin = "https://${hostname}";
      scopes = [
        "openid"
        "profile"
        "email"
      ];
    in
    {
      flux.dependsOn = [ "kaniop" ];

      resources.kanidmOAuth2Clients.${name}.spec = {
        kanidmRef = kanidm.ref;
        displayname = name;
        inherit origin;
        redirectUrl = [ "${origin}/oauth2/callback" ];
        scopeMap = [ { inherit group scopes; } ];
        disableConsentPrompt = true;
        # Kanidm has no offline_access yet: https://github.com/kanidm/kanidm/issues/4034
        refreshTokenExpiry = 7 * 24 * 3600;
        secretKeyAliases.clientSecret = [ "client-secret" ];
      };

      resources.securityPolicies.${name}.spec = {
        targetRefs = [
          (
            {
              group = "gateway.networking.k8s.io";
              kind = "HTTPRoute";
              name = httpRouteName;
            }
            // lib.optionalAttrs (sectionName != null) { inherit sectionName; }
          )
        ];
        oidc = {
          provider = {
            issuer = kanidm.issuer name;
            authorizationEndpoint = "${kanidm.origin}/ui/oauth2";
            tokenEndpoint = "${kanidm.origin}/oauth2/token";
          };
          clientID = name;
          clientSecret.name = "${name}-kanidm-oauth2-credentials";
          inherit scopes;
          redirectURL = "${origin}/oauth2/callback";
          # Only clears Envoy's cookies: Kanidm has no end-session endpoint.
          logoutPath = "/oauth2/logout";
          # Only navigations: polling SPAs would pile redirect cookies past the browser's limit.
          denyRedirect.headers = [
            {
              name = "Sec-Fetch-Mode";
              type = "RegularExpression";
              value = "cors|no-cors|same-origin|websocket";
            }
          ];
        };
      };
    };
in
{
  den.clusterMethods.mkOidcAuth = cluster: mkOidcAuth cluster.methods.kanidm;
}
