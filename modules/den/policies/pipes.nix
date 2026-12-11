# Quirk-collection pipes.
{ den, ... }:
let
  inherit (den.lib.policy) pipe;
in
{
  den.policies.routeros-device-collect-firewall = _: [
    (pipe.from "firewall" [
      # Predicate arg names are the entity-kind filter: a bare `_: true` matches
      # nothing, and `!= null` keeps deadnix from renaming the arg to `_`.
      (pipe.collectAll ({ network, ... }: network != null))
      (pipe.collectAll ({ cluster, ... }: cluster != null))
    ])
  ];

  den.schema.routerosDevice.includes = [
    den.policies.routeros-device-collect-firewall
  ];

  # Filtered after collecting: settings.services.k3s.clusterName is null on a non-k3s host.
  den.policies.cluster-collect-k3s-nodes =
    { cluster, ... }:
    [
      (pipe.from "k3s-nodes" [
        (pipe.collectAll ({ host, ... }: host != null))
        (pipe.filter (n: n.cluster == cluster.name))
      ])
    ];

  den.policies.host-collect-app-datasets = _: [
    (pipe.from "app-datasets" [ (pipe.collectAll ({ cluster, ... }: cluster != null)) ])
  ];

  den.policies.host-collect-k3s-nodes = _: [
    (pipe.from "k3s-nodes" [ (pipe.collectAll ({ host, ... }: host != null)) ])
  ];

  # Only k3s nodes consume these; on other hosts they'd be dead edges.
  den.schema.host.includes =
    [
      den.policies.host-collect-app-datasets
      den.policies.host-collect-k3s-nodes
    ]
    |> map (den.lib.policy.when ({ host, ... }: host.settings.services.k3s.clusterName != null));

  den.schema.cluster.includes = [
    den.policies.cluster-collect-k3s-nodes
  ];
}
