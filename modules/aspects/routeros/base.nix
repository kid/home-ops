# A RouterOS device's base configuration (interfaces, VLANs, addresses, DHCP,
# certificates, services, users), from the device's routerosInputs.base,
# precomputed on its own self-aspect (see modules/fleet/routeros/rb5009.nix)
# since they need cidrLib, which den's aspect content functions can't see.
# Also the stack's routeros provider, which every RouterOS aspect's resources
# go through. Two values come from the device itself, through data sources:
# its ports' MACs and max L2 MTUs, and its list of IP services.
#
# routeros_users/routeros_groups are merged in here instead, derived from
# the access-control model (modules/den/policies/users.nix): every registry
# user the device's gates (its environment's plus its own
# system-access-groups) admit gets an account, in the one `routeros`-labelled
# group of its closure; custom group policies come from den.routerosGroups.
{
  acl,
  den,
  lib,
  ...
}:
{
  den.aspects.routeros.base = {
    tofu =
      { routerosDevice, ... }:
      let
        inherit (routerosDevice.aspect.routerosInputs.base) inputs;

        groupOf =
          username: u:
          let
            groups = acl.labelled "routeros" (acl.closure u.groups);
          in
          if lib.length groups == 1 then
            lib.head groups
          else
            throw "den.users.registry.${username}: admitted to RouterOS device ${routerosDevice.name}, so it needs exactly one routeros-labelled den.accessGroups group, has ${
              if groups == [ ] then "none" else lib.concatStringsSep ", " groups
            }";

        registryUsers =
          den.users.registry
          |> lib.filterAttrs (_: acl.admits (acl.gatesFor routerosDevice))
          |> lib.mapAttrs (username: u: u // { routerosGroup = groupOf username u; });

        routeros_users = {
          # No password_item: op_item_routeros now names whichever fleet
          # user the provider connects as, not admin, so admin's password
          # must stay unmanaged rather than reuse that item.
          admin.disabled = true;
        }
        // lib.mapAttrs (
          username: u:
          {
            group = u.routerosGroup;
            password_item = "${lib.toUpper routerosDevice.name} - user - ${username}";
          }
          // lib.optionalAttrs (u.sshKeys != [ ]) { ssh_keys = u.sshKeys; }
        ) registryUsers;

        # Only the custom groups some user on this device is in: built-in
        # groups have no den.routerosGroups entry, and a device with no user
        # in a group shouldn't get that group either.
        referencedGroups = registryUsers |> lib.mapAttrsToList (_: u: u.routerosGroup) |> lib.unique;
        routeros_groups =
          den.routerosGroups
          |> lib.filterAttrs (name: _: lib.elem name referencedGroups)
          |> lib.mapAttrs (_: g: { inherit (g) policies; });

        # ros-base's variable defaults, applied to the device's inputs.
        ethernets =
          (inputs.ethernet_interfaces or { })
          |> lib.mapAttrs (
            _: e:
            {
              name = "";
              comment = "";
              bridge_port = true;
              mtu = null;
              l2mtu = null;
              interface_lists = [ ];
              tagged = [ ];
              untagged = null;
            }
            // e
          );
        vlans =
          (inputs.vlans or { })
          |> lib.mapAttrs (
            _: v:
            {
              mtu = 1500;
              interface_lists = [ ];
            }
            // v
          );
        bridgePorts = lib.filterAttrs (_: e: e.bridge_port) ethernets;
        users =
          routeros_users
          |> lib.mapAttrs (
            _: u:
            {
              group = "full";
              comment = null;
              disabled = false;
              ssh_keys = [ ];
              password_item = null;
            }
            // u
          );
        dhcpServers = inputs.dhcp_servers or { };

        bridge = "\${routeros_interface_bridge.base.name}";

        # Every VLAN an ethernet port carries, as ros-base collected them.
        vlanIds =
          ethernets
          |> lib.attrValues
          |> lib.concatMap (e: e.tagged ++ [ e.untagged ])
          |> lib.filter (id: id != null)
          |> lib.unique;

        interfaceLists =
          (lib.concatMap (e: e.interface_lists) (lib.attrValues ethernets))
          ++ (lib.concatMap (v: v.interface_lists) (lib.attrValues vlans))
          |> lib.unique;
        listMembers =
          interfaceLists
          |> lib.concatMap (
            list:
            (lib.attrNames (lib.filterAttrs (_: e: lib.elem list e.interface_lists) ethernets))
            ++ (lib.attrNames (lib.filterAttrs (_: v: lib.elem list v.interface_lists) vlans))
            |> map (interface: {
              inherit list interface;
            })
          );

        sshKeys =
          users
          |> lib.concatMapAttrs (
            user: u:
            lib.imap0 (i: key: lib.nameValuePair "${user}_${toString i}" { inherit user key; }) u.ssh_keys
            |> lib.listToAttrs
          );

        staticLeases =
          dhcpServers
          |> lib.concatMapAttrs (
            server: _:
            (inputs.dhcp_static_leases or { }).${server} or [ ]
            |> map (
              lease:
              lib.nameValuePair "${server}_${lib.replaceStrings [ ":" ] [ "_" ] lease.mac}" (
                lease // { inherit server; }
              )
            )
            |> lib.listToAttrs
          );

        refs = type: names: map (name: "${type}.base_${name}") names;
        ethernetRefs = refs "routeros_interface_ethernet" (lib.attrNames ethernets);
        vlanRefs = refs "routeros_interface_vlan" (lib.attrNames vlans);
        listRefs = refs "routeros_interface_list" interfaceLists;
        enabledServices = builtins.toJSON [
          "api-ssl"
          "www-ssl"
          "ssh"
          "winbox"
        ];
        sslServices = builtins.toJSON [
          "api-ssl"
          "www-ssl"
        ];
        nonNull = lib.filterAttrs (_: v: v != null);
      in
      {
        # true for the first apply against a factory-reset device: the
        # provider then connects as admin with no password over plain HTTP
        # (`just tofu routeros-<device> apply -var bootstrap=true`).
        variable.bootstrap = {
          type = "bool";
          default = false;
        };

        # The device's login: whichever fleet user op_item_routeros names.
        data.onepassword_item = {
          routeros = {
            vault = inputs.op_vault;
            title = inputs.op_item_routeros;
          };
        }
        // (
          users
          |> lib.filterAttrs (_: u: u.password_item != null)
          |> lib.mapAttrs' (
            name: u:
            lib.nameValuePair "base_user_${name}" {
              vault = inputs.op_vault;
              title = u.password_item;
            }
          )
        );

        # The stack's routeros provider.
        provider.routeros.default = {
          hosturl = "\${var.bootstrap ? \"http://${routerosDevice.routerosEndpoint}\" : data.onepassword_item.routeros.url}";
          username = "\${var.bootstrap ? \"admin\" : data.onepassword_item.routeros.username}";
          password = "\${var.bootstrap ? \"\" : data.onepassword_item.routeros.password}";
          insecure = true;
          # System objects are only removed from the state, not the device.
          suppress_syso_del_warn = true;
        };

        # The device's built-in admin user (routeros_users.admin above)
        # already exists. A no-op once it's in state.
        import = [
          {
            to = "routeros_system_user.base_admin";
            id = "name=admin";
          }
        ];

        data.routeros_interfaces.base = { };
        data.routeros_ip_services.base.filter.dynamic = "false";

        locals = {
          # The bridge takes its first port's MAC, so it keeps it across reboots.
          base_bridge_macs = "\${[for _, ifce in data.routeros_interfaces.base.interfaces : ifce.mac_address if contains(${builtins.toJSON (lib.attrNames bridgePorts)}, ifce.default_name)]}";
          base_ethernet_max_l2mtu = "\${{ for _, ifce in data.routeros_interfaces.base.interfaces : ifce.default_name => ifce.max_l2mtu if ifce.type == \"ether\" }}";
        };

        resource = {
          routeros_system_identity.base.name = inputs.hostname;
          routeros_system_clock.base = {
            time_zone_name = inputs.timezone or "Europe/Brussels";
            time_zone_autodetect = false;
          };
          routeros_ipv6_settings.base.disable_ipv6 = true;

          routeros_system_ntp_server.base.enabled = inputs.ntp_server_enabled or false;
          routeros_system_ntp_client.base = {
            enabled = true;
            mode = "unicast";
            servers = inputs.ntp_servers or [ "time.cloudflare.com" ];
          };

          routeros_tool_mac_server.base = {
            depends_on = listRefs;
            allowed_interface_list = inputs.mgmt_interface_list or "all";
          };
          routeros_tool_mac_server_winbox.base = {
            depends_on = listRefs;
            allowed_interface_list = inputs.mgmt_interface_list or "all";
          };
          routeros_ip_neighbor_discovery_settings.base = {
            depends_on = listRefs;
            discover_interface_list = inputs.mgmt_interface_list or "all";
          };
          routeros_tool_bandwidth_server.base.enabled = false;

          routeros_system_certificate = {
            base_local_root_cert = {
              name = "local-root-cert";
              common_name = "local-root-cert";
              key_size = "prime256v1";
              key_usage = [
                "key-cert-sign"
                "crl-sign"
              ];
              trusted = true;
              sign = [ { } ];
            };
            # Named after its creation time, then kept: a new name would
            # replace the certificate the services use.
            base_webfig = {
              name = "webfig-\${timestamp()}";
              common_name = "webfig";
              subject_alt_name = lib.concatStringsSep "," inputs.certificate_alt_names;
              country = inputs.certificate_country or "BE";
              locality = inputs.certificate_locality or "BRU";
              organization = inputs.certificate_organization or "kidibox.net";
              unit = inputs.certificate_unit or "home";
              days_valid = 3650;
              key_usage = [
                "key-cert-sign"
                "crl-sign"
                "digital-signature"
                "key-agreement"
                "tls-server"
              ];
              key_size = "prime256v1";
              trusted = true;
              sign = [ { ca = "\${routeros_system_certificate.base_local_root_cert.name}"; } ];
              lifecycle.ignore_changes = [ "name" ];
            };
          };

          # Every non-dynamic service the device has (but reverse-proxy):
          # only the encrypted ones and SSH/Winbox enabled, over webfig's
          # certificate.
          routeros_ip_service.base_services = {
            for_each = "\${{ for svc in data.routeros_ip_services.base.services : svc.name => svc if svc.name != \"reverse-proxy\" }}";
            numbers = "\${each.key}";
            port = "\${each.value.port}";
            disabled = "\${!contains(${enabledServices}, each.key)}";
            tls_version = "\${contains(${sslServices}, each.key) ? \"only-1.2\" : null}";
            certificate = "\${contains(${sslServices}, each.key) ? routeros_system_certificate.base_webfig.name : null}";
            address = "0.0.0.0/0";
          };
          routeros_ip_ssh_server.base = {
            strong_crypto = true;
            host_key_type = "ed25519";
          };

          routeros_interface_bridge.base = nonNull {
            name = inputs.bridge_name;
            comment = inputs.bridge_comment or "";
            mtu = if inputs.bridge_mtu or null != null then toString inputs.bridge_mtu else null;
            vlan_filtering = true;
            ingress_filtering = true;
            auto_mac = "\${length(local.base_bridge_macs) == 0}";
            admin_mac = "\${try(local.base_bridge_macs[0], null)}";
          };

          routeros_interface_ethernet = lib.mapAttrs' (
            port: e:
            lib.nameValuePair "base_${port}" (nonNull {
              factory_name = port;
              name = if e.name != "" then e.name else port;
              inherit (e) comment;
              mtu = if e.mtu != null then toString e.mtu else null;
              # A bridge port without its own l2mtu gets the port's max.
              l2mtu =
                if e.l2mtu != null then
                  e.l2mtu
                else if e.bridge_port then
                  "\${local.base_ethernet_max_l2mtu[\"${port}\"]}"
                else
                  null;
            })
          ) ethernets;

          routeros_interface_bridge_port = lib.mapAttrs' (
            port: e:
            lib.nameValuePair "base_${port}" (nonNull {
              inherit bridge;
              interface = port;
              inherit (e) comment;
              pvid = e.untagged;
              frame_types =
                if e.untagged != null && e.tagged != [ ] then
                  "admit-all"
                else if e.untagged != null then
                  "admit-only-untagged-and-priority-tagged"
                else
                  "admit-only-vlan-tagged";
            })
          ) bridgePorts;

          routeros_interface_vlan = lib.mapAttrs' (
            key: v:
            lib.nameValuePair "base_${key}" {
              interface = bridge;
              inherit (v) name vlan_id;
              mtu = toString v.mtu;
            }
          ) vlans;

          routeros_interface_bridge_vlan =
            vlanIds
            |> map (
              id:
              lib.nameValuePair "base_${toString id}" {
                inherit bridge;
                vlan_ids = [ (toString id) ];
                tagged = [ bridge ] ++ lib.attrNames (lib.filterAttrs (_: e: lib.elem id e.tagged) ethernets);
                untagged = lib.attrNames (lib.filterAttrs (_: e: e.untagged == id) ethernets);
              }
            )
            |> lib.listToAttrs;

          routeros_interface_list =
            interfaceLists |> map (list: lib.nameValuePair "base_${list}" { name = list; }) |> lib.listToAttrs;
          routeros_interface_list_member =
            listMembers
            |> map (
              m:
              lib.nameValuePair "base_${m.list}-${m.interface}" {
                depends_on = listRefs ++ ethernetRefs ++ vlanRefs;
                inherit (m) interface list;
              }
            )
            |> lib.listToAttrs;

          routeros_ip_address = lib.mapAttrs' (
            interface: address:
            lib.nameValuePair "base_${interface}" {
              depends_on = ethernetRefs ++ vlanRefs;
              inherit interface address;
            }
          ) (inputs.ip_addresses or { });

          routeros_ip_dhcp_client =
            inputs.dhcp_clients or [ ]
            |> map (
              c:
              lib.nameValuePair "base_${c.interface}" {
                depends_on = ethernetRefs ++ [ "routeros_interface_bridge.base" ];
                inherit (c) interface;
                use_peer_dns = c.use_peer_dns or true;
                use_peer_ntp = c.use_peer_ntp or true;
              }
            )
            |> lib.listToAttrs;

          # One DHCP server per dhcp_servers entry, on the interface it's
          # keyed by, with that network's static leases.
          routeros_ip_pool = lib.mapAttrs' (
            server: s:
            lib.nameValuePair "base_dhcp_${server}" {
              depends_on = refs "routeros_ip_address" (lib.attrNames (inputs.ip_addresses or { }));
              comment = "${server} DHCP Pool";
              name = "${server}-dhcp-pool";
              ranges = s.dhcp_pool or [ "\${cidrhost(\"${s.cidr}\", 200)}-\${cidrhost(\"${s.cidr}\", 254)}" ];
            }
          ) dhcpServers;
          routeros_ip_dhcp_server_network = lib.mapAttrs' (
            server: s:
            lib.nameValuePair "base_dhcp_${server}" (nonNull {
              depends_on = refs "routeros_ip_address" (lib.attrNames (inputs.ip_addresses or { }));
              comment = "${server} DHCP Network";
              address = s.cidr;
              domain = s.domain or null;
              gateway = s.gateway or null;
              ntp_server = s.ntp_servers or null;
              dns_server = s.dns_servers or null;
              dns_none = (s.dns_servers or [ ]) == [ ];
            })
          ) dhcpServers;
          routeros_ip_dhcp_server = lib.mapAttrs' (
            server: _:
            lib.nameValuePair "base_dhcp_${server}" {
              depends_on = refs "routeros_ip_address" (lib.attrNames (inputs.ip_addresses or { }));
              comment = "${server} DHCP Server";
              name = server;
              interface = server;
              address_pool = "\${routeros_ip_pool.base_dhcp_${server}.name}";
              client_mac_limit = 1;
              conflict_detection = false;
              dynamic_lease_identifiers = "client-mac,client-id";
              lease_time = "1d";
            }
          ) dhcpServers;
          routeros_ip_dhcp_server_lease = lib.mapAttrs' (
            key: lease:
            lib.nameValuePair "base_dhcp_${key}" {
              server = "\${routeros_ip_dhcp_server.base_dhcp_${lease.server}.name}";
              inherit (lease) address;
              mac_address = lease.mac;
              comment = lease.name;
            }
          ) staticLeases;

          routeros_system_user_group = lib.mapAttrs' (
            name: g:
            lib.nameValuePair "base_${name}" {
              inherit name;
              policy = g.policies;
            }
          ) routeros_groups;
          routeros_system_user = lib.mapAttrs' (
            name: u:
            lib.nameValuePair "base_${name}" (nonNull {
              depends_on = refs "routeros_system_user_group" (lib.attrNames routeros_groups);
              inherit name;
              # Left unset (and so blank) without a password_item.
              password =
                if u.password_item != null then "\${data.onepassword_item.base_user_${name}.password}" else null;
              inherit (u) group comment disabled;
              lifecycle.prevent_destroy = true;
            })
          ) users;
          routeros_system_user_sshkeys = lib.mapAttrs' (
            key: k:
            lib.nameValuePair "base_${key}" {
              user = "\${routeros_system_user.base_${k.user}.name}";
              inherit (k) key;
            }
          ) sshKeys;
        };

        # From the catalog's ros-base module, which the stack called until
        # these were ported. Drop once applied.
        moved =
          let
            singles = {
              "routeros_system_identity.identity" = "routeros_system_identity.base";
              "routeros_system_clock.timezone" = "routeros_system_clock.base";
              "routeros_ipv6_settings.disable" = "routeros_ipv6_settings.base";
              "routeros_system_ntp_server.server" = "routeros_system_ntp_server.base";
              "routeros_system_ntp_client.client" = "routeros_system_ntp_client.base";
              "routeros_tool_mac_server.self" = "routeros_tool_mac_server.base";
              "routeros_tool_mac_server_winbox.self" = "routeros_tool_mac_server_winbox.base";
              "routeros_ip_neighbor_discovery_settings.self" = "routeros_ip_neighbor_discovery_settings.base";
              "routeros_tool_bandwidth_server.self" = "routeros_tool_bandwidth_server.base";
              "routeros_system_certificate.local-root-cert" = "routeros_system_certificate.base_local_root_cert";
              "routeros_system_certificate.webfig" = "routeros_system_certificate.base_webfig";
              "routeros_ip_service.all" = "routeros_ip_service.base_services";
              "routeros_ip_ssh_server.self" = "routeros_ip_ssh_server.base";
              "routeros_interface_bridge.bridge" = "routeros_interface_bridge.base";
            };
            # The module's for_each resource `type.name`, one per key.
            each =
              type: name: keys:
              keys
              |> map (k: lib.nameValuePair ''${type}.${name}["${k}"]'' "${type}.base_${k}")
              |> lib.listToAttrs;
            dhcp =
              dhcpServers
              |> lib.concatMapAttrs (
                server: _:
                let
                  module = ''module.dhcp_server["${server}"]'';
                in
                {
                  "${module}.routeros_ip_pool.self" = "routeros_ip_pool.base_dhcp_${server}";
                  "${module}.routeros_ip_dhcp_server_network.self" =
                    "routeros_ip_dhcp_server_network.base_dhcp_${server}";
                  "${module}.routeros_ip_dhcp_server.self" = "routeros_ip_dhcp_server.base_dhcp_${server}";
                }
              );
            leases = lib.mapAttrs' (
              key: lease:
              lib.nameValuePair ''module.dhcp_server["${lease.server}"].routeros_ip_dhcp_server_lease.self["${lease.mac}"]'' "routeros_ip_dhcp_server_lease.base_dhcp_${key}"
            ) staticLeases;
          in
          singles
          // each "routeros_interface_ethernet" "ethernet" (lib.attrNames ethernets)
          // each "routeros_interface_bridge_port" "ethernet_ports" (lib.attrNames bridgePorts)
          // each "routeros_interface_vlan" "vlans" (lib.attrNames vlans)
          // each "routeros_interface_bridge_vlan" "bridge_vlans" (map toString vlanIds)
          // each "routeros_interface_list" "lists" interfaceLists
          // each "routeros_interface_list_member" "lists_members" (
            map (m: "${m.list}-${m.interface}") listMembers
          )
          // each "routeros_ip_address" "addresses" (lib.attrNames (inputs.ip_addresses or { }))
          // each "routeros_ip_dhcp_client" "self" (map (c: c.interface) (inputs.dhcp_clients or [ ]))
          // each "routeros_system_user_group" "groups" (lib.attrNames routeros_groups)
          // each "routeros_system_user" "users" (lib.attrNames users)
          // each "routeros_system_user_sshkeys" "users_keys" (lib.attrNames sshKeys)
          // dhcp
          // leases
          |> lib.mapAttrsToList (
            from: to: {
              from = "module.base.${from}";
              inherit to;
            }
          );
      };
  };
}
