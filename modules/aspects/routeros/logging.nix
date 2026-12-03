# Sends a RouterOS device's log to the syslog gateway of every cluster that
# runs one (kubernetes/opentelemetry-collector/syslog.nix): BSD syslog over
# UDP, from the device's management address. The memory and echo rules stay.
# BSD syslog over TCP has no delimiter between entries, hence UDP.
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
      action = cluster: "\${routeros_system_logging_action.logging_${cluster}.name}";
    in
    {
      resource.routeros_system_logging_action = lib.mapAttrs' (
        cluster: address:
        lib.nameValuePair "logging_${cluster}" {
          # RouterOS takes only letters and digits in an action's name.
          name =
            "syslog"
            + (
              cluster
              |> lib.stringToCharacters
              |> lib.filter (c: builtins.match "[A-Za-z0-9]" c != null)
              |> lib.concatStrings
            );
          target = "remote";
          remote = address;
          remote_port = 5514;
          remote_protocol = "udp";
          remote_log_format = "syslog";
          syslog_time_format = "bsd-syslog";
          src_address = routerosDevice.routerosEndpoint;
        }
      ) gateways;

      resource.routeros_system_logging =
        gateways
        |> lib.attrNames
        |> lib.concatMap (
          cluster:
          map (
            topic:
            lib.nameValuePair "logging_${cluster}_${topic}" {
              topics = [ topic ];
              action = action cluster;
            }
          ) topics
        )
        |> lib.listToAttrs;
    };
}
