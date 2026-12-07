# Cloudflare DNS records no cluster owns.
{ config, lib, ... }:
let
  zoneId = "dba2b63221015f1957d718defbf6b871";
  # rb5009's IP Cloud DDNS name, hand-copied from the rb5009 stack's output.
  rb5009DnsName = "hcy083ckp76.sn.mynetname.net";
  homeDomain = config.den.fleet.domain;

  records = {
    ${homeDomain} = {
      content = rb5009DnsName;
      comment = "rb5009 public address (MikroTik IP Cloud)";
    };
    "vpn.${homeDomain}" = {
      content = homeDomain;
      comment = "WireGuard endpoint on rb5009";
    };
  };

  resourceName = lib.replaceStrings [ "." ] [ "_" ];
in
{
  den.aspects.cloudflare.dns.tofu = {
    resource.cloudflare_dns_record = lib.mapAttrs' (
      name: record:
      lib.nameValuePair (resourceName name) {
        zone_id = zoneId;
        inherit name;
        inherit (record) content comment;
        type = "CNAME";
        proxied = false;
        ttl = 300;
      }
    ) records;
  };
}
