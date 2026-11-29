# Network entity schema and instance registry.
#
# One entry per VLAN. A network is declared like a device
# (den.networks.<name> = { vlanId = ...; }) and fanned into the fleet's scope
# by den.policies.fleet-to-networks (modules/den/policies/fleet.nix). Any
# module can declare one (modules/fleet/clusters/prd.nix declares its own).
#
# This registry only holds the *declared* fields — cidr computation from
# den.fleet.cidrBase happens in den.fleet.networks
# (modules/den/schema/fleet.nix).
{ lib, den, ... }:
{
  config.den.schema.network.isEntity = true;

  options.den.networks = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }:
        {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "Network (VLAN) name";
            };

            vlanId = lib.mkOption {
              type = lib.types.ints.u16;
              description = "802.1Q VLAN ID";
            };

            prefix = lib.mkOption {
              type = lib.types.ints.between 0 32;
              default = 24;
              description = "Subnet prefix length carved out of den.fleet.cidrBase";
            };

            domain = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "DNS domain for this network, e.g. \${name}.\${den.fleet.domain}";
            };

            interfaceLists = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "RouterOS interface lists this network's members belong to";
            };

            routed = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Whether this VLAN gets an L3 gateway/cidr at all (false for lab-only L2 VLANs)";
            };

            dhcp = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Whether rb5009 runs a DHCP server for this VLAN";
            };

            mtu = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.positive;
              default = null;
              description = "Bridge VLAN MTU override";
            };

            cidr = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Explicit CIDR override — skips the den.fleet.cidrBase/vlanId computation";
            };

            dhcpGateway = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "DHCP gateway override (defaults to the network's own .1 address)";
            };

            dhcpAdvertiseGateway = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "Whether the DHCP server hands out a default gateway (false for an address-only VLAN multi-homed hosts must not route through)";
            };

            dhcpDnsServers = lib.mkOption {
              type = lib.types.nullOr (lib.types.listOf lib.types.str);
              default = null;
              description = "DHCP DNS servers override (defaults to the network's own .1 address)";
            };

            dhcpNtpServers = lib.mkOption {
              type = lib.types.nullOr (lib.types.listOf lib.types.str);
              default = null;
              description = "DHCP NTP servers override (defaults to the network's own .1 address)";
            };

            aspect = lib.mkOption {
              type = lib.types.raw;
              default = den.aspects.${name} or { };
              defaultText = "den.aspects.<name>";
              description = "Aspect that configures this network";
            };

            internetAccess = lib.mkOption {
              type = lib.types.nullOr lib.types.bool;
              default = null;
              description = ''
                Whether this network gets an auto-generated "Allow WAN" forward-chain rule
                (modules/aspects/routeros/internet-access.nix). null = no rule at all
                (e.g. Storage); true = enabled; false = declared but disabled (e.g. IotLocal,
                not yet ready to go live).
              '';
            };
          };
        }
      )
    );
    default = { };
    description = "Network (VLAN) entity registry for den";
  };
}
