# Fleet topology policies.
#
# Wires the scope tree: flake -> fleet -> {network, routerosDevice, cluster,
# host, tofuStack}. Adapted from nix-config's modules/den/policies/fleet.nix;
# hosts follow den's "Access Control & Environments" guide, resolved under
# the fleet instead of den's default flake-system walk.
{
  lib,
  den,
  config,
  ...
}:
let
  inherit (den.lib.policy) resolve;
in
{
  # flake -> fleet: the single fleet entity (modules/den/schema/fleet.nix),
  # bound to den.aspects.fleet so fleet-level aspects contribute content.
  den.policies.to-fleet = _: [
    (resolve.to "fleet" {
      fleet = config.den.fleet;
    })
  ];

  # fleet -> named tofu stacks (modules/den/schema/tofuStacks.nix).
  den.policies.fleet-to-tofu-stacks =
    _:
    den.tofuStacks
    |> builtins.attrValues
    |> map (tofuStack: resolve.to "tofuStack" { inherit tofuStack; });

  den.policies.fleet-to-routeros-devices =
    _:
    den.routerosDevices
    |> builtins.attrValues
    |> map (routerosDevice: resolve.to "routerosDevice" { inherit routerosDevice; });

  den.policies.fleet-to-networks =
    _: den.networks |> builtins.attrValues |> map (network: resolve.to "network" { inherit network; });

  den.policies.fleet-to-clusters =
    _: den.clusters |> builtins.attrValues |> map (cluster: resolve.to "cluster" { inherit cluster; });

  # fleet -> hosts: resolve and instantiate (nixosConfigurations) every
  # den.hosts entry. Replaces den's system-to-os-outputs, so host scopes see
  # `fleet`. Test-only hosts (intoAttr = [ ]) are skipped.
  den.policies.fleet-to-hosts =
    _:
    den.hosts
    |> builtins.attrValues
    |> lib.concatMap builtins.attrValues
    |> lib.concatMap (
      host:
      lib.optionals (host.intoAttr != [ ]) [
        (resolve.to "host" { inherit host; })
        (den.lib.policy.instantiate host)
      ]
    );

  den.schema.flake.includes = [ den.policies.to-fleet ];
  den.schema.fleet.isEntity = true;
  den.schema.fleet.includes = [
    den.policies.fleet-to-tofu-stacks
    den.policies.fleet-to-routeros-devices
    den.policies.fleet-to-networks
    den.policies.fleet-to-clusters
    den.policies.fleet-to-hosts
  ];
  den.schema.flake-system.excludes = [ den.policies.system-to-os-outputs ];
}
