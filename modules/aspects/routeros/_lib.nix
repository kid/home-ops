# Helpers shared by the RouterOS device files (modules/fleet/routeros/*.nix)
# and the RouterOS stack aspects next to this file. Leading underscore:
# import-tree skips any path containing `/_`, so this is an ordinary Nix file,
# imported directly, not a dendritic module.
{ lib }:
{
  allVlanIds =
    networks: networks |> lib.mapAttrsToList (_: net: net.vlanId) |> lib.sort (a: b: a < b);

  # routerosInputs.base's `vlans` entries (name, vlan_id, mtu?,
  # interface_lists?), read by modules/aspects/routeros/base.nix.
  toVlanInput =
    net:
    {
      inherit (net) name;
      vlan_id = net.vlanId;
    }
    // lib.optionalAttrs (net.mtu != null) { inherit (net) mtu; }
    // lib.optionalAttrs (net.interfaceLists != [ ]) { interface_lists = net.interfaceLists; };

  # routerosInputs.firewall's `vlans` entries — address
  # is the router's own IP on this VLAN (host 1, same as rb5009.nix's own
  # ip_addresses), used to scope firewall's per-VLAN self-access rules
  # instead of querying the live device for it.
  toFirewallVlanInput = net: {
    inherit (net) name;
    vlan_id = net.vlanId;
    address = net.methods.host 1;
  };

  # Groups every den.devices interface by network and reshapes each into the
  # dhcp_static_leases shape ({name, mac, address}) — den.devices already
  # resolves `address` itself (modules/den/schema/devices.nix), no cidrLib
  # needed here. Keyed the same way dhcp_servers already is (network's own
  # .name), which base.nix matches them on. Safe regardless of den.devices'
  # attrset-iteration order: RouterOS lease resources are keyed by MAC
  # address, not list position.
  staticLeasesByNetwork =
    devices:
    devices
    |> builtins.attrValues
    |> lib.concatMap (
      d:
      map (i: {
        inherit (d) name;
        inherit (i) network mac address;
      }) d.interfaces
    )
    |> lib.groupBy (i: i.network)
    |> lib.mapAttrs (_: map (i: removeAttrs i [ "network" ]));

  # Inputs every RouterOS stack shares; each aspect reads the ones it uses.
  sharedInputs = {
    bridge_name = "bridge1";
    dns_upstream_servers = [
      "9.9.9.9"
      "149.112.112.112"
    ];
    mgmt_interface_list = "MANAGEMENT";
    wan_interface_list = "WAN";
    op_vault = "home-ops";
  };
}
