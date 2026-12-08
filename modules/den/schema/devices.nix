# Network client-device registry (MAC/IP/VLAN), feeding DHCP static leases.
{
  lib,
  config,
  ...
}:
let
  # Flake-root config, shadowed by the submodule's own `config`.
  rootConfig = config;
in
{
  options.den.devices = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, config, ... }:
        {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "Device name";
            };

            # The first interface is the device's primary address.
            interfaces = lib.mkOption {
              type = lib.types.nonEmptyListOf (
                lib.types.submodule (
                  { config, ... }:
                  {
                    options = {
                      network = lib.mkOption {
                        type = lib.types.str;
                        description = "Name of the den.networks entry this interface is on";
                      };

                      hostNum = lib.mkOption {
                        type = lib.types.ints.unsigned;
                        description = "Host number within the network's CIDR (can be an arbitrary computed expression, e.g. for a device whose address encodes a different VLAN's numbering scheme)";
                      };

                      mac = lib.mkOption {
                        type = lib.types.str;
                        description = "MAC address";
                      };

                      mtu = lib.mkOption {
                        type = lib.types.nullOr lib.types.ints.positive;
                        default = rootConfig.den.networks.${config.network}.mtu;
                        defaultText = "<network's mtu>";
                        description = "Interface MTU, e.g. a trunk carrying a jumbo-frame VLAN";
                      };

                      tagged = lib.mkOption {
                        type = lib.types.bool;
                        default = false;
                        description = "Reaches the device as an 802.1Q VLAN on its first interface's NIC (set mac to that NIC's MAC), not on a NIC of its own; on a device whose NIC carries only tagged VLANs, on the NIC a RouterOS port's `peer.interface` names";
                      };

                      wifi = lib.mkOption {
                        type = lib.types.bool;
                        default = false;
                        description = "Associates over the CAPsMAN Wi-Fi (whichever access point it roams to), on its network's passphrase group, instead of a cable";
                      };

                      address = lib.mkOption {
                        type = lib.types.str;
                        default = rootConfig.den.fleet.networks.${config.network}.methods.host config.hostNum;
                        defaultText = "<network's resolved methods.host> hostNum";
                        description = "Resolved IP address (network.cidr host'd at hostNum)";
                      };
                    };
                  }
                )
              );
              description = "Network attachments (VLAN/host-number/MAC)";
            };

            accessPoint = lib.mkOption {
              type = lib.types.bool;
              default = false;
              description = "A CAPsMAN access point, radiating the Wi-Fi its RouterOS controller provisions (routerosInputs.capsman)";
            };

            address = lib.mkOption {
              type = lib.types.str;
              default = (builtins.head config.interfaces).address;
              defaultText = "<first interface's address>";
              description = "Primary IP address";
            };

            oobHostNum = lib.mkOption {
              type = lib.types.ints.unsigned;
              readOnly = true;
              default =
                let
                  iface = builtins.head config.interfaces;
                in
                (rootConfig.den.networks.${iface.network}.vlanId * 256) + iface.hostNum;
              defaultText = "<first interface's VLAN id> * 256 + <its hostNum>";
              description = "Host number of the device's out-of-band controller (IPMI, KVM) on Management";
            };
          };
        }
      )
    );
    default = { };
    description = "Network client device registry (hostname/interfaces) — used to derive dhcp_static_leases";
  };
}
