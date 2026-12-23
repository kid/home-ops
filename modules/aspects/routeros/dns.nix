# DNS resolver and static records of a RouterOS device.
# With a dns_resolver input, Netwatch owns the upstream servers: the resolver while it
# answers, dns_upstream_servers otherwise.
{ lib, ... }:
{
  den.aspects.routeros.dns.tofu =
    { routerosDevice, ... }:
    let
      inherit (routerosDevice.aspect.routerosInputs.dns) inputs;
      resolver = inputs.dns_resolver or null;
      setServers = servers: "/ip dns set servers=${lib.concatStringsSep "," servers}";
    in
    lib.recursiveUpdate
      {
        resource.routeros_ip_dns.dns = {
          allow_remote_requests = true;
          servers = inputs.dns_upstream_servers;
          max_concurrent_queries = 200;
          max_concurrent_tcp_sessions = 40;
          cache_size = 1048576;
          cache_max_ttl = "1d";
        }
        // lib.optionalAttrs (resolver != null) {
          lifecycle.ignore_changes = [ "servers" ];
        };

        locals.dns_static_records = lib.mapAttrs (_: record: {
          inherit (record) address;
          type = record.type or "A";
          disabled = record.disabled or false;
          comment = record.comment or null;
        }) inputs.dns_static_records;

        resource.routeros_ip_dns_record.dns = {
          for_each = "\${local.dns_static_records}";
          name = "\${each.key}";
          address = "\${each.value.address}";
          type = "\${each.value.type}";
          disabled = "\${each.value.disabled}";
          comment = "\${each.value.comment}";
        };
      }
      (
        lib.optionalAttrs (resolver != null) {
          resource.routeros_tool_netwatch.dns_resolver = {
            name = "dns-resolver";
            comment = "Use ${resolver.address} as the DNS upstream while it resolves ${resolver.probe_host}";
            type = "dns";
            host = resolver.probe_host;
            dns_server = resolver.address;
            record_type = "A";
            interval = "10s";
            timeout = "2s";
            # The default 5m would keep the previous servers that long after a reboot.
            startup_delay = "30s";
            up_script = ''
              ${setServers [ resolver.address ]}
              :log warning "dns-resolver: ${resolver.address} is up, using it as the DNS upstream"
            '';
            down_script = ''
              ${setServers inputs.dns_upstream_servers}
              :log warning "dns-resolver: ${resolver.address} is down, falling back to ${lib.concatStringsSep "," inputs.dns_upstream_servers}"
            '';
          };
        }
      );
}
