# DNS resolver and static records of a RouterOS device.
{ lib, ... }:
{
  den.aspects.routeros.dns.tofu =
    { routerosDevice, ... }:
    let
      inherit (routerosDevice.aspect.routerosInputs.dns) inputs;
    in
    {
      resource.routeros_ip_dns.dns = {
        allow_remote_requests = true;
        servers = inputs.dns_upstream_servers;
        max_concurrent_queries = 200;
        max_concurrent_tcp_sessions = 40;
        cache_size = 1048576;
        cache_max_ttl = "1d";
      };

      locals.dns_static_records = lib.mapAttrs (_: record: {
        inherit (record) address;
        type = record.type or "A";
        disabled = record.disabled or false;
        comment = record.comment or null;
      }) inputs.dns_static_records;

      moved =
        lib.attrNames inputs.dns_static_records
        |> map (name: {
          from = "routeros_ip_dns_record.dns_${lib.replaceStrings [ "." ] [ "_" ] name}";
          to = "routeros_ip_dns_record.dns[\"${name}\"]";
        });

      resource.routeros_ip_dns_record.dns = {
        for_each = "\${local.dns_static_records}";
        name = "\${each.key}";
        address = "\${each.value.address}";
        type = "\${each.value.type}";
        disabled = "\${each.value.disabled}";
        comment = "\${each.value.comment}";
      };
    };
}
