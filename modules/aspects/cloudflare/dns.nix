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
in
{
  den.aspects.cloudflare.dns.tofu = {
    locals.cloudflare_dns_records = records;

    moved =
      lib.attrNames records
      |> map (name: {
        from = "cloudflare_dns_record.${lib.replaceStrings [ "." ] [ "_" ] name}";
        to = "cloudflare_dns_record.dns[\"${name}\"]";
      });

    resource.cloudflare_dns_record.dns = {
      for_each = "\${local.cloudflare_dns_records}";
      zone_id = zoneId;
      name = "\${each.key}";
      content = "\${each.value.content}";
      comment = "\${each.value.comment}";
      type = "CNAME";
      proxied = false;
      ttl = 300;
    };
  };
}
