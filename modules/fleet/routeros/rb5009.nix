# rb5009's RouterOS stack inputs (base/capsman/dns/firewall/qos/wireguard),
# read by the shared modules/aspects/routeros/* aspects that make up its tofu
# stack (generated/stacks/routeros/rb5009).
{
  lib,
  den,
  config,
  ...
}:
let
  rosLib = import ../../aspects/routeros/_lib.nix { inherit lib; };
  inherit (rosLib)
    toVlanInput
    toFirewallVlanInput
    sharedInputs
    staticLeasesByNetwork
    ;

  inherit (config.den.fleet) networks;

  allVlanIds = rosLib.allVlanIds networks;
  routedNetworks = lib.filterAttrs (_: net: net.routed) networks;

  # Every RouterOS stack logs in as whichever fleet user op_item_routeros
  # names (currently kid, not admin; vault "home-ops", mirrors the K8s
  # ClusterSecretStore convention).
  commonInputs = {
    hostname = "rb5009";
    op_item_routeros = "RB5009 - user - kid";
  };

  cidrHostPrefixed = net: hostnum: "${net.methods.host hostnum}/${toString net.prefix}";

  wireguardPort = 51820;

  dnsServersFor =
    net: if net.dhcpDnsServers != null then net.dhcpDnsServers else [ (net.methods.host 1) ];
  ntpServersFor =
    net: if net.dhcpNtpServers != null then net.dhcpNtpServers else [ (net.methods.host 1) ];
in
{
  den.routerosDevices.rb5009 = {
    system-access-groups = [ "admins" ];
    hostname = "rb5009";
    routerosEndpoint = "10.99.0.1";
    certificateAltNames = [
      "DNS:rb5009"
      "DNS:rb5009.kidibox.net"
      "IP:10.99.0.1"
      "IP:192.168.88.1"
    ];
  };

  den.aspects.rb5009 = {
    includes = [
      den.aspects.routeros.base
      den.aspects.routeros.capsman
      den.aspects.routeros.dns
      den.aspects.routeros.logging
      den.aspects.routeros.firewall
      den.aspects.routeros.qos
      den.aspects.routeros.wireguard
    ];

    routerosInputs = {
      base = {
        inputs =
          sharedInputs
          // commonInputs
          // {
            certificate_alt_names = [
              "DNS:rb5009"
              "DNS:rb5009.kidibox.net"
              "IP:10.99.0.1"
              "IP:192.168.88.1"
            ];

            ntp_server_enabled = true;

            routeros_endpoint = "10.99.0.1";

            # routeros_groups/routeros_users are contributed centrally by
            # modules/aspects/routeros/base.nix, derived from the
            # access-control model (system-access-groups above, den.accessGroups,
            # den.routerosGroups) — not hand-written per device. Per-user
            # passwords come from 1Password: admin reuses op_item_routeros
            # above, every other user needs an item titled
            # "RB5009 - user - <username>" in vault op_vault.

            vlans = lib.mapAttrs (_: toVlanInput) networks;

            # `peer`: what the port is cabled to, for the cabling diagram
            # (modules/flake/diagrams.nix); not read by the RouterOS stack.
            # Each cable is declared on one side only.
            ethernet_interfaces = {
              "sfp-sfpplus1" = {
                comment = "uplink to crs320";
                tagged = allVlanIds;
                peer = {
                  node = "crs320";
                  interface = "sfp-sfpplus1";
                };
              };
              ether1 = {
                comment = "k3s-prd-0";
                untagged = networks.K3s.vlanId;
                peer.node = "k3s-prd-0";
              };
              ether2 = {
                comment = "switch";
                untagged = networks.Management.vlanId;
                peer = {
                  node = "crs320";
                  interface = "ether2";
                };
              };
              ether3 = {
                comment = "capxr1";
                tagged = allVlanIds;
                peer = {
                  node = "capxr1";
                  interface = "ether1";
                };
              };
              ether4 = {
                comment = "capxr0";
                tagged = allVlanIds;
                peer = {
                  node = "capxr0";
                  interface = "ether1";
                };
              };
              ether5 = {
                comment = "uzg-01";
                untagged = networks.IotLocal.vlanId;
                peer.node = "uzg-01";
              };
              ether6 = {
                comment = "sma-inverter";
                untagged = networks.IotLocal.vlanId;
                peer.node = "sma-inverter";
              };
              ether7 = {
                comment = "oob";
                bridge_port = false;
                interface_lists = [ "MANAGEMENT" ];
              };
              ether8 = {
                comment = "wan";
                bridge_port = false;
                interface_lists = [ "WAN" ];
                peer.node = "internet";
              };
            };

            ip_addresses = {
              ether7 = "192.168.88.1/24";
              ether8 = "192.168.100.2/24";
            }
            // lib.mapAttrs (_: net: cidrHostPrefixed net 1) routedNetworks;

            dhcp_clients = [
              {
                interface = "ether8";
                use_peer_dns = false;
                # The cable modem's own DHCP server answers with a
                # 192.168.100.x lease until it has synced with the ISP (after
                # a power outage the router boots first), and nothing renews
                # it once the modem is online: drop such a lease until the
                # ISP's server answers.
                script = ''
                  :if ($bound = 1) do={
                    :local addr [:toip $"lease-address"]
                    :if ($addr in 192.168.100.0/24) do={
                      :log warning "ether8: modem bootstrap lease $addr, releasing in 30s"
                      :delay 30s
                      /ip dhcp-client release [find interface="ether8"]
                    }
                  }
                '';
              }
            ];

            dhcp_servers = {
              ether7 = {
                cidr = "192.168.88.0/24";
                gateway = null;
                dns_servers = [ ];
              };
            }
            // lib.mapAttrs (_: net: {
              inherit (net) cidr domain gateway;
              dns_servers = dnsServersFor net;
              ntp_servers = ntpServersFor net;
            }) routedNetworks;

            dhcp_static_leases = staticLeasesByNetwork config.den.devices;
          };
      };

      capsman = {
        inputs =
          sharedInputs
          // commonInputs
          // {
            capsman_interfaces = [ networks.Management.name ];

            # SSID (field "ssid") + one field per passphrase_groups key.
            op_item_wifi = "RB5009 - wifi";

            passphrase_groups = {
              "${networks.Trusted.name}" = {
                vlan_id = networks.Trusted.vlanId;
              };
              "${networks.Guest.name}" = {
                vlan_id = networks.Guest.vlanId;
                isolated = true;
              };
              "${networks.IotLocal.name}" = {
                vlan_id = networks.IotLocal.vlanId;
                isolated = true;
              };
              "${networks.IotInternet.name}" = {
                vlan_id = networks.IotInternet.vlanId;
                isolated = true;
              };
            };
          };
      };

      dns = {
        inputs =
          sharedInputs
          // commonInputs
          // {
            dns_static_records = {
              "doorbell.${networks.IotLocal.domain}" = {
                inherit (config.den.devices.doorbell) address;
              };
              "sma-inverter.${networks.IotLocal.domain}" = {
                inherit (config.den.devices.sma-inverter) address;
              };
            }
            # <host>.<network domain> for every interface of every NixOS host.
            // (
              config.den.devices
              |> lib.filterAttrs (name: _: config.den.hosts.x86_64-linux ? ${name})
              |> lib.mapAttrsToList (
                name: d:
                map (
                  i: lib.nameValuePair "${name}.${networks.${i.network}.domain}" { inherit (i) address; }
                ) d.interfaces
              )
              |> lib.concatLists
              |> lib.listToAttrs
            );
          };
      };

      firewall = {
        inputs =
          sharedInputs
          // commonInputs
          // {
            vlans = lib.mapAttrs (_: toFirewallVlanInput) routedNetworks;

            # Only genuinely device/topology-specific rules stay here — the
            # per-network "Allow WAN" rule (den.networks.<name>.internetAccess)
            # and K3s's cluster-specific rules (den.aspects.prd.firewall, in
            # modules/fleet/clusters/prd.nix) now arrive via the `firewall` quirk,
            # merged in by modules/aspects/routeros/firewall.nix.
            vlans_input_rules = {
              "${networks.Trusted.name}" = [
                {
                  action = "accept";
                  dst_address = networks.Management.methods.host 1;
                  comment = "Allow access to Management from Trusted";
                }
              ];
            };

            input_rules = [
              {
                action = "accept";
                protocol = "udp";
                dst_port = toString wireguardPort;
                comment = "Allow WireGuard";
              }
            ];

            vlans_forward_rules = {
              "${networks.Trusted.name}" = [
                {
                  action = "accept";
                  out_interface = networks.Management.name;
                  comment = "Allow access to Management";
                }
                {
                  action = "accept";
                  out_interface_list = "all";
                  comment = "Allow access to all vlans";
                }
              ];
            };
          };
      };

      qos = {
        inputs =
          sharedInputs
          // commonInputs
          // {
            wan_interface = "ether8";
            limit_tx = "18M";
            limit_rx = "900M";
          };
      };

      wireguard = {
        inputs =
          sharedInputs
          // commonInputs
          // {
            interface_name = "WireGuard";
            listen_port = wireguardPort;
            address = "10.0.90.1/24";
            interface_list = "MANAGEMENT";
            peers = {
              fw13 = {
                public_key = "VU9KFnxmX/hCVfILJOP/9tQ/fn8tsNybd4J+2D4YWSg=";
                address = "10.0.90.2";
                # Repo-relative; fw13's copy: modules/fleet/hosts/fw13.nix.
                preshared_key_file = "secrets/hosts/fw13/wg-home-psk.sops";
              };
            };
          };
      };
    };
  };
}
