# crs320's RouterOS stack inputs. rb5009 routes its management network: apply rb5009's stack first.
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

  managementHostNum = 2;
  managementMac = "f4:1e:57:d1:75:94";
in
{
  den.routerosDevices.crs320 = {
    system-access-groups = [ "admins" ];
    hostname = "crs320";
    routerosEndpoint = "10.99.0.2";
    tofu.dependsOn = [ "routeros-rb5009" ];
    certificateAltNames = [
      "DNS:crs320"
      "DNS:crs320.kidibox.net"
      "IP:10.99.0.2"
      "IP:192.168.88.1"
    ];
  };

  den.devices.crs320 = {
    interfaces = [
      {
        network = "Management";
        hostNum = managementHostNum;
        mac = managementMac;
      }
    ];
  };

  den.aspects.crs320 = {
    includes = [
      den.aspects.routeros.base
      den.aspects.routeros.logging
    ];

    routerosInputs = {
      base = {
        inputs =
          sharedInputs
          // routedVia networks.Management
          // {
            hostname = "crs320";

            routeros_endpoint = "10.99.0.2";

            certificate_alt_names = [
              "DNS:crs320"
              "DNS:crs320.kidibox.net"
              "IP:10.99.0.2"
              "IP:192.168.88.1"
            ];

            vlans = {
              Management = toVlanInput networks.Management;
            };

            # `peer` feeds the cabling diagram only; the uplink and ether2 are declared on rb5009.
            ethernet_interfaces = {
              "sfp-sfpplus1" = {
                comment = "uplink to rb5009";
                tagged = allVlanIds;
              };
              "sfp-sfpplus3" = {
                comment = "k3s-prd-1";
                untagged = networks.K3s.vlanId;
                peer.node = "k3s-prd-1";
              };
              "sfp-sfpplus4" = {
                comment = "spare";
                tagged = allVlanIds;
              };
              ether1 = {
                comment = "vulkan";
                untagged = networks.Trusted.vlanId;
                tagged = [ networks.Management.vlanId ];
                peer.node = "vulkan";
              };
              ether2 = {
                comment = "rb5009";
                untagged = networks.Management.vlanId;
              };
              ether10 = {
                comment = "doorbell";
                untagged = networks.IotLocal.vlanId;
                peer.node = "doorbell";
              };
              ether11 = {
                comment = "petdoor";
                untagged = networks.IotInternet.vlanId;
              };
              ether14 = {
                comment = "k3s-prd-1-ipmi";
                untagged = networks.Management.vlanId;
                peer.node = "k3s-prd-1-ipmi";
              };
              ether16 = {
                comment = "k3s-prd-0-kvm";
                untagged = networks.Management.vlanId;
              };
              ether17 = {
                comment = "oob";
                bridge_port = false;
                interface_lists = [ "MANAGEMENT" ];
              };
            };

            ip_addresses = {
              ether17 = "192.168.88.1/24";
              Management = "${config.den.devices.crs320.address}/${toString networks.Management.prefix}";
            };

            dhcp_servers = {
              ether17 = {
                cidr = "192.168.88.0/24";
                dns_servers = [ ];
              };
            };
          };
      };
    };
  };
}
