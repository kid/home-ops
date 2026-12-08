# CAPsMAN access point: hands the cAP's radios to its controller. Bootstrapped in-band
# on its trunk (.#routeros-bootstrap, modules/aspects/routeros/_lib.nix).
_:
let
  datapath = "\${routeros_wifi_datapath.cap.name}";
in
{
  den.aspects.routeros.cap.tofu =
    { routerosDevice, ... }:
    let
      inherit (routerosDevice.aspect.routerosInputs.cap) inputs;
      radios = [
        "wifi1"
        "wifi2"
      ];
    in
    {
      # The radios exist from the start; no-ops once in the state.
      import = map (radio: {
        to = "routeros_wifi.cap[\"${radio}\"]";
        id = "default_name=${radio}";
      }) radios;

      moved = map (radio: {
        from = "routeros_wifi.cap_${radio}";
        to = "routeros_wifi.cap[\"${radio}\"]";
      }) radios;

      # Traffic is processed on the cAP: its radios join its own bridge only through a local
      # datapath, as in RouterOS's CAP-mode default config. CAPsMAN's datapath.bridge alone
      # leaves them out of it, and clients associate but pass no traffic.
      resource.routeros_wifi_datapath.cap = {
        name = "capdp";
        bridge = "\${routeros_interface_bridge.base.name}";
      };

      resource.routeros_wifi_cap.cap = {
        enabled = true;
        discovery_interfaces = [ "\${routeros_interface_vlan.base[\"${inputs.management}\"].name}" ];
        inherit (inputs) caps_man_addresses;
        slaves_datapath = datapath;
      };

      resource.routeros_wifi.cap = {
        for_each = "\${toset(${builtins.toJSON radios})}";
        name = "\${each.key}";
        configuration.manager = "capsman";
        datapath.config = datapath;
      };
    };
}
