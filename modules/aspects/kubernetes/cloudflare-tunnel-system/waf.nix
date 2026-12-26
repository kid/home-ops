# Cloudflare WAF custom rules on the cluster's zone, in front of the tunnel:
# scanner paths are blocked everywhere, and only BE/FR reach anything but the
# GitHub webhooks. The zone's one custom-phase ruleset (5 rules on the free plan).
{ lib, ... }:
let
  countries = [
    "BE"
    "FR"
  ];
  # Called by GitHub, from US addresses.
  webhookApps = [
    "flux-webhook"
    "renovate-webhook"
  ];
  scannerPaths = [
    "/wp-"
    "/xmlrpc.php"
    "/.env"
    "/.git"
    "phpmyadmin"
    "/cgi-bin"
  ];

  quotedSet = values: "{${values |> map (v: ''"${v}"'') |> lib.concatStringsSep " "}}";
in
{
  den.aspects.kubernetes.cloudflare-tunnel-system.cloudflared.waf.tofu =
    { cluster, ... }:
    {
      resource.cloudflare_ruleset.cloudflared_waf = {
        zone_id = cluster.cloudflare.zoneId;
        name = "home-ops WAF";
        kind = "zone";
        phase = "http_request_firewall_custom";
        rules = [
          {
            description = "Block scanner paths";
            action = "block";
            expression =
              scannerPaths
              |> map (p: ''lower(http.request.uri.path) contains "${p}"'')
              |> lib.concatStringsSep " or ";
            enabled = true;
          }
          {
            description = "Block countries other than ${lib.concatStringsSep ", " countries}, except the webhooks";
            action = "block";
            expression = "not ip.src.country in ${quotedSet countries} and not http.host in ${
              webhookApps |> map cluster.methods.mkAppHostname |> quotedSet
            }";
            enabled = true;
          }
        ];
      };
    };
}
