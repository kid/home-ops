# The cluster's egress IPs this node carries, on its primary NIC.
# /32: an address in the VLAN's /24 could become the node's source address.
{ config, den, ... }:
let
  clusters = config.den.clusters or { };
in
{
  den.aspects.services.k3s.egress-gateway.nixos =
    { host, lib, ... }:
    let
      inherit (host.settings.services.k3s) clusterName;
      cluster = clusters.${clusterName};
    in
    {
      assertions =
        cluster.egressGateways
        |> lib.mapAttrsToList (
          app: nodes: {
            assertion = nodes ? ${host.name};
            message = "den.clusters.${clusterName}.egressGateways.${app} has no address for ${host.name}";
          }
        );

      systemd.network.networks."10-${lib.toLower cluster.network}".address =
        cluster.egressGateways
        |> lib.mapAttrsToList (_: nodes: nodes.${host.name} or null)
        |> lib.filter (address: address != null)
        |> map (address: "${address}/32");
    };

  den.aspects.services.k3s.cilium.includes = [ den.aspects.services.k3s.egress-gateway ];
}
