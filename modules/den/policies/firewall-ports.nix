# Collects den.quirks.firewall-ports onto every cluster, keeping only its own.
{ den, ... }:
let
  inherit (den.lib.policy) pipe;
in
{
  den.policies.cluster-collect-firewall-ports =
    { cluster, ... }:
    let
      own = cluster.name;
    in
    [
      (pipe.from "firewall-ports" [
        # A bare `_: true` predicate matches nothing: the arg name is the entity-kind filter.
        (pipe.collectAll ({ cluster, ... }: cluster.name == own))
        (pipe.collectAll ({ host, ... }: host != null))
        (pipe.filter (p: p.cluster or own == own))
      ])
    ];

  den.schema.cluster.includes = [ den.policies.cluster-collect-firewall-ports ];
}
