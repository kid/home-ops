# CAPsMAN access point: hands the cAP's radios to its controller. Bootstrapped in-band
# on its trunk (.#routeros-bootstrap, modules/aspects/routeros/_lib.nix).
{ lib, ... }:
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
}
