# Sends a RouterOS device's log to each cluster's syslog gateway.
# UDP: BSD syslog over TCP has no delimiter between entries.
{
  config,
  den,
  lib,
  ...
}:
let
  # A rule passes entries that have all its topics: one rule per topic.
  topics = [
    "info"
    "warning"
    "error"
    "critical"
  ];
in
{
  den.aspects.routeros.logging.tofu =
    { routerosDevice, ... }:
    let
      gateways =
        config.den.clusters
        |> lib.filterAttrs (_: c: c.includesAspect den.aspects.kubernetes.opentelemetry-collector-syslog)
        |> lib.mapAttrs (_: c: c.networks.loadBalancer.assignments.syslog);
    in
    {
      locals.logging_gateways = lib.mapAttrs (cluster: address: {
        inherit address;
        # RouterOS takes only letters and digits in an action's name.
        name =
          "syslog"
          + (
            cluster
            |> lib.stringToCharacters
            |> lib.filter (c: builtins.match "[A-Za-z0-9]" c != null)
            |> lib.concatStrings
          );
      }) gateways;
      locals.logging_rules =
        gateways
        |> lib.attrNames
        |> lib.concatMap (
          cluster:
          map (
            topic:
            lib.nameValuePair "${cluster}-${topic}" {
              inherit cluster topic;
            }
          ) topics
        )
        |> lib.listToAttrs;

      moved =
        lib.attrNames gateways
        |> lib.concatMap (
          cluster:
          [
            {
              from = "routeros_system_logging_action.logging_${cluster}";
              to = "routeros_system_logging_action.logging[\"${cluster}\"]";
            }
          ]
          ++ map (topic: {
            from = "routeros_system_logging.logging_${cluster}_${topic}";
            to = "routeros_system_logging.logging[\"${cluster}-${topic}\"]";
          }) topics
        );

      resource.routeros_system_logging_action.logging = {
        for_each = "\${local.logging_gateways}";
        name = "\${each.value.name}";
        target = "remote";
        remote = "\${each.value.address}";
        remote_port = 5514;
        remote_protocol = "udp";
        remote_log_format = "syslog";
        syslog_time_format = "bsd-syslog";
        src_address = routerosDevice.routerosEndpoint;
      };

      resource.routeros_system_logging.logging = {
        for_each = "\${local.logging_rules}";
        topics = [ "\${each.value.topic}" ];
        action = "\${routeros_system_logging_action.logging[each.value.cluster].name}";
      };
    };
}
