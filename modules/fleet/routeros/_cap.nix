# A cAP's RouterOS stack inputs: its radios provisioned by rb5009's CAPsMAN. ether1 is its
# only connected port, a trunk from rb5009: bootstrapped in-band on it.
name:
{
  lib,
  den,
  config,
  ...
}:
let
  rosLib = import ../../aspects/routeros/_lib.nix { inherit lib; };
  inherit (rosLib) toVlanInput sharedInputs routedVia;

  inherit (config.den.fleet) networks;

  allVlanIds = rosLib.allVlanIds networks;

  # rb5009 keeps its static lease, reserving the address.
  inherit (config.den.devices.${name}) address;
  certificateAltNames = [
    "DNS:${name}"
    "DNS:${name}.kidibox.net"
    "IP:${address}"
  ];
  management = networks.Management;
in
{
  den.routerosDevices.${name} = {
    system-access-groups = [ "admins" ];
    hostname = name;
    routerosEndpoint = address;
    inherit certificateAltNames;
    # Cabled to rb5009, whose CAPsMAN provisions its radios.
    tofu.dependsOn = [ "routeros-rb5009" ];
  };

  den.aspects.${name} = {
    includes = [
      den.aspects.routeros.base
      den.aspects.routeros.cap
      den.aspects.routeros.logging
    ];

    routerosInputs = {
      base = {
        inputs =
          sharedInputs
          // routedVia management
          // {
            hostname = name;

            routeros_endpoint = address;

            certificate_alt_names = certificateAltNames;

            vlans = {
              Management = toVlanInput management;
            };

            # The uplink cable is declared on rb5009.
            ethernet_interfaces = {
              ether1 = {
                comment = "uplink to rb5009";
                tagged = allVlanIds;
              };
            };

            ip_addresses = {
              Management = "${address}/${toString management.prefix}";
            };
          };
      };

      cap = {
        inputs = {
          management = management.name;
          caps_man_addresses = [ config.den.routerosDevices.rb5009.routerosEndpoint ];
        };
      };
    };
  };
}
