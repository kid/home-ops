# crs320's RouterOS stack inputs: a single "base" stack (generated/stacks/routeros/crs320).
# rb5009 routes its management network, so apply rb5009's stack first.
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

  managementHostNum = 2;
  managementMac = "f4:1e:57:d1:75:94";
in
{
  den.routerosDevices.crs320 = {
    system-access-groups = [ "admins" ];
    hostname = "crs320";
    routerosEndpoint = "10.99.0.2";
    certificateAltNames = [
      "DNS:crs320"
      "DNS:crs320.kidibox.net"
      "IP:10.99.0.2"
      "IP:192.168.88.1"
    ];
  };

  # crs320's own entry in the network client-device registry — its
  # Management-VLAN address/MAC, the single source of truth other
  # routerosDevices/aspects reference (e.g. rb5009's dhcp_static_leases/
  # firewall-rule entries for crs320, via config.den.devices.crs320).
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
    includes = [ den.aspects.routeros.base ];

    routerosInputs = {
      base = {
        inputs = sharedInputs // {
          hostname = "crs320";

          op_item_routeros = "CRS320 - user - kid";

          routeros_endpoint = "10.99.0.2";

          # routeros_groups/routeros_users are contributed centrally by
          # modules/aspects/routeros/base.nix, derived from the
          # access-control model (system-access-groups above, den.accessGroups,
          # den.routerosGroups) — not hand-written per device. Per-user
          # passwords come from 1Password: admin reuses op_item_routeros
          # above, every other user needs an item titled
          # "CRS320 - user - <username>" in vault op_vault.

          certificate_alt_names = [
            "DNS:crs320"
            "DNS:crs320.kidibox.net"
            "IP:10.99.0.2"
            "IP:192.168.88.1"
          ];

          vlans = {
            Management = toVlanInput networks.Management;
          };

          # `peer`: what the port is cabled to, for the topology diagrams
          # (modules/flake/topology.nix); not read by the RouterOS stack.
          # The uplink and ether2 are declared on rb5009's side.
          ethernet_interfaces = {
            "sfp-sfpplus1" = {
              comment = "uplink to rb5009";
              tagged = allVlanIds;
            };
            "sfp-sfpplus3" = {
              comment = "node1";
              untagged = networks.Servers.vlanId;
              peer.node = "node1";
            };
            "sfp-sfpplus4" = {
              comment = "spare";
              tagged = allVlanIds;
            };
            ether1 = {
              # NB: "command" is not a field modules/aspects/routeros/base.nix
              # reads (it wants "comment"), so it's ignored. Intentional, not a
              # bug to fix.
              command = "vulkan";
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
              comment = "node1-ipmi";
              untagged = networks.Management.vlanId;
              peer.node = "node1-ipmi";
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
