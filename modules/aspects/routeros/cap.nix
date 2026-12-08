# CAPsMAN access point: hands the cAP's radios to its controller. A cAP is reset to an
# empty config that runs `.#routeros-bootstrap-<device>`, which brings up only the
# management path; the first apply imports it into the base aspect's resources.
#
#   scp "$(nix build --print-out-paths .#routeros-bootstrap-<device>)" admin@<address>:bootstrap.rsc
#   /system reset-configuration no-defaults=yes skip-backup=yes run-after-reset=bootstrap.rsc
#   just tofu routeros-<device> plan -var bootstrap=true [-var bootstrap_password=…]
{ config, lib, ... }:
let
  # What bootstrap.rsc creates, named as the base aspect names it.
  bootstrapOf =
    device:
    let
      base = device.aspect.routerosInputs.base.inputs;
      inherit (device.aspect.routerosInputs.cap) inputs;
      vlan = base.vlans.${inputs.management};
    in
    {
      bridge = base.bridge_name;
      inherit (inputs) uplink;
      inherit (vlan) name;
      vlanId = toString vlan.vlan_id;
    };

  caps = lib.filterAttrs (_: d: d.aspect.routerosInputs ? cap) config.den.routerosDevices;
in
{
  den.aspects.routeros.cap.tofu =
    { routerosDevice, ... }:
    let
      inherit (routerosDevice.aspect.routerosInputs.cap) inputs;
      b = bootstrapOf routerosDevice;
      radios = [
        "wifi1"
        "wifi2"
      ];
    in
    {
      # No-ops once in the state.
      import = [
        {
          to = "routeros_interface_bridge.base";
          id = "name=${b.bridge}";
        }
        {
          to = "routeros_interface_bridge_port.base_${b.uplink}";
          id = "interface=${b.uplink}";
        }
        {
          to = "routeros_interface_bridge_vlan.base_${b.vlanId}";
          id = "vlan_ids=${b.vlanId}";
        }
        {
          to = "routeros_interface_vlan.base_${inputs.management}";
          id = "name=${b.name}";
        }
        {
          to = "routeros_ip_dhcp_client.base_${b.name}";
          id = "interface=${b.name}";
        }
      ]
      ++ map (radio: {
        to = "routeros_wifi.cap_${radio}";
        id = "default_name=${radio}";
      }) radios;

      resource.routeros_wifi_cap.cap = {
        enabled = true;
        discovery_interfaces = [ "\${routeros_interface_vlan.base_${inputs.management}.name}" ];
        inherit (inputs) caps_man_addresses;
      };

      resource.routeros_wifi =
        radios
        |> map (
          radio:
          lib.nameValuePair "cap_${radio}" {
            name = radio;
            configuration.manager = "capsman";
          }
        )
        |> lib.listToAttrs;
    };

  perSystem =
    { pkgs, ... }:
    {
      packages = lib.mapAttrs' (
        name: device:
        let
          b = bootstrapOf device;
        in
        lib.nameValuePair "routeros-bootstrap-${name}" (
          pkgs.writeText "bootstrap.rsc" ''
            # ${name}: the management VLAN on ${b.uplink}, for its tofu stack's bootstrap apply.
            # VLAN filtering starts on, with the VLAN's entry: enabling it later would cut it off.
            :delay 15s
            /interface bridge add name=${b.bridge} vlan-filtering=yes ingress-filtering=yes
            /interface bridge port add bridge=${b.bridge} interface=${b.uplink} frame-types=admit-only-vlan-tagged
            /interface bridge vlan add bridge=${b.bridge} vlan-ids=${b.vlanId} tagged=${b.bridge},${b.uplink}
            /interface vlan add name=${b.name} interface=${b.bridge} vlan-id=${b.vlanId}
            /ip dhcp-client add interface=${b.name}
          ''
        )
      ) caps;
    };
}
