# Helpers shared by the RouterOS device files and stack aspects.
{ lib }:
{
  allVlanIds =
    networks: networks |> lib.mapAttrsToList (_: net: net.vlanId) |> lib.sort (a: b: a < b);

  toVlanInput =
    net:
    {
      inherit (net) name;
      vlan_id = net.vlanId;
    }
    // lib.optionalAttrs (net.mtu != null) { inherit (net) mtu; }
    // lib.optionalAttrs (net.interfaceLists != [ ]) { interface_lists = net.interfaceLists; };

  # address is the router's own IP on the VLAN.
  toFirewallVlanInput = net: {
    inherit (net) name;
    vlan_id = net.vlanId;
    address = net.methods.host 1;
  };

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
