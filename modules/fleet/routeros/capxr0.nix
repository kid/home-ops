# capxr0's RouterOS stack inputs: a cAP on rb5009's ether4, its radios provisioned by
# rb5009's CAPsMAN. Bootstrapped in-band (modules/aspects/routeros/cap.nix).
{
  lib,
  den,
  config,
  ...
}:
let
  rosLib = import ../../aspects/routeros/_lib.nix { inherit lib; };
  inherit (rosLib) toVlanInput sharedInputs;

  inherit (config.den.fleet) networks;

  allVlanIds = rosLib.allVlanIds networks;

  name = "capxr0";
  # rb5009's static lease, from den.devices.
  inherit (config.den.devices.${name}) address;
  certificateAltNames = [
    "DNS:${name}"
    "DNS:${name}.kidibox.net"
    "IP:${address}"
    "IP:192.168.88.1"
  ];
in
{
  den.routerosDevices.${name} = {
    system-access-groups = [ "admins" ];
    hostname = name;
    routerosEndpoint = address;
    inherit certificateAltNames;
  };

  den.aspects.${name} = {
    includes = [
      den.aspects.routeros.base
      den.aspects.routeros.cap
      den.aspects.routeros.logging
    ];

    routerosInputs = {
      base = {
        inputs = sharedInputs // {
          hostname = name;

          op_item_routeros = "CAPXR0 - user - kid";

          routeros_endpoint = address;

          # Each non-admin user needs a "CAPXR0 - user - <username>" item in op_vault.

          certificate_alt_names = certificateAltNames;

          vlans = {
            Management = toVlanInput networks.Management;
          };

          # The uplink cable is declared on rb5009.
          ethernet_interfaces = {
            ether1 = {
              comment = "uplink to rb5009";
              tagged = allVlanIds;
            };
            ether2 = {
              comment = "oob";
              bridge_port = false;
              interface_lists = [ "MANAGEMENT" ];
            };
          };

          ip_addresses = {
            ether2 = "192.168.88.1/24";
          };

          # Address, route and DNS from rb5009; NTP stays on the base aspect's servers.
          dhcp_clients = [
            {
              interface = networks.Management.name;
              use_peer_ntp = false;
            }
          ];

          dhcp_servers = {
            ether2 = {
              cidr = "192.168.88.0/24";
              dns_servers = [ ];
            };
          };
        };
      };

      cap = {
        inputs = {
          uplink = "ether1";
          management = "Management";
          caps_man_addresses = [ config.den.routerosDevices.rb5009.routerosEndpoint ];
        };
      };
    };
  };
}
