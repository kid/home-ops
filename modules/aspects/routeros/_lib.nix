# Helpers shared by the RouterOS device files and stack aspects.
{ lib }:
rec {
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

  # What a device's bootstrap.rsc creates after an empty reset, so its stack's bootstrap
  # apply can reach it: an address on its OOB port when it has one, else its management
  # VLAN on the trunk carrying it, plus its default route when it has a gateway. imports
  # adopts those objects into the base aspect's resources, and a route made by hand
  # before. The script's admin password is filled in at upload (.#routeros-bootstrap).
  bootstrapOf =
    device: inputs:
    let
      ethernets = inputs.ethernet_interfaces or { };
      addresses = inputs.ip_addresses or { };
      isMgmt = x: lib.elem inputs.mgmt_interface_list (x.interface_lists or [ ]);
      bridge = inputs.bridge_name;
      hostOf = address: address |> lib.splitString "/" |> lib.head;
      exactlyOne =
        what: xs:
        if lib.length xs == 1 then
          lib.head xs
        else
          throw "RouterOS device ${device}: bootstrap needs exactly one ${what}, has ${toString (lib.length xs)}";

      oobPorts =
        ethernets
        |> lib.filterAttrs (port: e: !(e.bridge_port or true) && isMgmt e && addresses ? ${port})
        |> lib.attrNames;

      vlan =
        inputs.vlans or { }
        |> lib.attrValues
        |> lib.filter isMgmt
        |> exactlyOne "management VLAN";
      vlanId = toString vlan.vlan_id;
      trunk =
        ethernets
        |> lib.filterAttrs (_: e: (e.bridge_port or true) && lib.elem vlan.vlan_id (e.tagged or [ ]))
        |> lib.attrNames
        |> exactlyOne "bridge port carrying VLAN ${vlanId} tagged";
      gateway = inputs.gateway or null;

      # A failing command ends the script: the on-error still removes it, password and all.
      script = body: ''
        :delay 15s
        :do {
        /user set admin password="@ADMIN_PASSWORD@"
        ${body}${
          lib.optionalString (gateway != null) "\n/ip route add dst-address=0.0.0.0/0 gateway=${gateway}"
        }
        } on-error={ :log error "bootstrap.rsc failed" }
        /file remove [find where name~"bootstrap.rsc"]
      '';
      routeImports = lib.optional (gateway != null) {
        to = "routeros_ip_route.base_default";
        id = "dst_address=0.0.0.0/0";
      };
    in
    if oobPorts != [ ] then
      let
        port = exactlyOne "OOB port" oobPorts;
      in
      {
        host = hostOf addresses.${port};
        script = script "/ip address add address=${addresses.${port}} interface=${port}";
        imports = [
          {
            to = "routeros_ip_address.base[\"${port}\"]";
            id = "interface=${port}";
          }
        ]
        ++ routeImports;
      }
    else
      let
        address =
          addresses.${vlan.name}
            or (throw "RouterOS device ${device}: bootstrap needs ip_addresses.${vlan.name}");
      in
      {
        host = hostOf address;
        # VLAN filtering starts on, with the VLAN's entry: enabling it later would cut it off.
        script = script ''
          /interface bridge add name=${bridge} vlan-filtering=yes ingress-filtering=yes
          /interface bridge port add bridge=${bridge} interface=${trunk} frame-types=admit-only-vlan-tagged
          /interface bridge vlan add bridge=${bridge} vlan-ids=${vlanId} tagged=${bridge},${trunk}
          /interface vlan add name=${vlan.name} interface=${bridge} vlan-id=${vlanId}
          /ip address add address=${address} interface=${vlan.name}'';
        imports = [
          {
            to = "routeros_interface_bridge.base";
            id = "name=${bridge}";
          }
          {
            to = "routeros_interface_bridge_port.base[\"${trunk}\"]";
            id = "interface=${trunk}";
          }
          {
            to = "routeros_interface_bridge_vlan.base[\"${vlanId}\"]";
            id = "vlan_ids=${vlanId}";
          }
          {
            to = "routeros_interface_vlan.base[\"${vlan.name}\"]";
            id = "name=${vlan.name}";
          }
          {
            to = "routeros_ip_address.base[\"${vlan.name}\"]";
            id = "interface=${vlan.name}";
          }
        ]
        ++ routeImports;
      };

  # A device's default route and resolver on a network rb5009 routes.
  routedVia = net: {
    inherit (net) gateway;
    dns_servers = if net.dhcpDnsServers != null then net.dhcpDnsServers else [ net.gateway ];
  };

  # One item per user, in op_vault, holding its password on every device.
  userItem = username: "RouterOS - user - ${username}";

  sharedInputs = {
    bridge_name = "bridge1";
    dns_upstream_servers = [
      "9.9.9.9"
      "149.112.112.112"
    ];
    mgmt_interface_list = "MANAGEMENT";
    wan_interface_list = "WAN";
    op_vault = "home-ops";
    # The provider's login on every device.
    op_item_routeros = userItem "kid";
  };
}
