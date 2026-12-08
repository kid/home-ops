# A RouterOS device's base configuration and the stack's routeros provider.
{
  acl,
  config,
  den,
  lib,
  ...
}:
let
  rosLib = import ./_lib.nix { inherit lib; };
  bootstrapOf = device: rosLib.bootstrapOf device.name device.aspect.routerosInputs.base.inputs;
in
{
  den.aspects.routeros.base = {
    tofu =
      { routerosDevice, ... }:
      let
        inherit (routerosDevice.aspect.routerosInputs.base) inputs;
        bootstrap = bootstrapOf routerosDevice;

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
          # Unmanaged: op_item_routeros holds the provider's fleet user, not admin.
          # The bootstrap apply logs in as admin, so it stays enabled until the next apply.
          admin.disabled = "\${!var.bootstrap}";
        }
        // lib.mapAttrs (
          username: u:
          {
            group = u.routerosGroup;
            password_item = rosLib.userItem username;
          }
          // lib.optionalAttrs (u.sshKeys != [ ]) { ssh_keys = u.sshKeys; }
        ) registryUsers;

        referencedGroups = registryUsers |> lib.mapAttrsToList (_: u: u.routerosGroup) |> lib.unique;
        routeros_groups =
          den.routerosGroups
          |> lib.filterAttrs (name: _: lib.elem name referencedGroups)
          |> lib.mapAttrs (_: g: { inherit (g) policies; });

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

        # A bridge port carrying a jumbo-frame VLAN gets its max L2 MTU, so the tagged
        # frames fit; the others keep RouterOS's default.
        jumboVlanIds =
          config.den.fleet.networks
          |> lib.attrValues
          |> lib.filter (net: net.mtu != null && net.mtu > 1500)
          |> map (net: net.vlanId);
        carriesJumbo =
          e:
          e.bridge_port
          && lib.any (id: lib.elem id jumboVlanIds) (
            e.tagged ++ lib.optional (e.untagged != null) e.untagged
          );
        jumboPorts = lib.filterAttrs (_: carriesJumbo) ethernets;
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

        # mktxp's read-only API user per cluster; pod traffic is masqueraded to its node.
        mktxpClusters = lib.filterAttrs (
          _: c: c.includesAspect den.aspects.kubernetes.mktxp
        ) config.den.clusters;
        mktxpGroup = lib.optionalAttrs (mktxpClusters != { }) {
          base_mktxp = {
            name = "mktxp";
            policy = [
              "api"
              "read"
            ];
          };
        };
        perMktxpCluster =
          f: lib.mapAttrs' (name: c: lib.nameValuePair "base_mktxp_${name}" (f name c)) mktxpClusters;
      in
      {
        # For the first apply after an empty reset that ran the device's bootstrap.rsc: admin,
        # over plain HTTP on its bootstrap address, both left enabled. The next apply,
        # through op_item_routeros, disables them.
        variable.bootstrap = {
          type = "bool";
          default = false;
        };

        data.onepassword_vault = perMktxpCluster (_: c: { name = c.secrets.onepasswordVault; });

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

        provider.routeros.default = {
          hosturl = "\${var.bootstrap ? \"http://${bootstrap.host}\" : \"https://${routerosDevice.routerosEndpoint}\"}";
          username = "\${var.bootstrap ? \"admin\" : data.onepassword_item.routeros.username}";
          # bootstrap.rsc gives admin the fleet user's password.
          password = "\${data.onepassword_item.routeros.password}";
          insecure = true;
          # System objects are only removed from the state, not the device.
          suppress_syso_del_warn = true;
        };

        # The built-in admin user already exists; the rest is what bootstrap.rsc created.
        # Imports of resources already in the state are no-ops.
        import = [
          {
            to = "routeros_system_user.base_admin";
            id = "name=admin";
          }
        ]
        ++ bootstrap.imports;

        data.routeros_interfaces.base = { };
        data.routeros_ip_services.base.filter.dynamic = "false";

        locals = {
          # The bridge takes its first port's MAC, so it keeps it across reboots.
          base_bridge_macs = "\${[for _, ifce in data.routeros_interfaces.base.interfaces : ifce.mac_address if contains(${builtins.toJSON (lib.attrNames bridgePorts)}, ifce.default_name)]}";
        }
        // lib.optionalAttrs (jumboPorts != { }) {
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
            # Name fixed at creation: a new one would replace the certificate the services use.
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

          routeros_ip_service.base_services = {
            for_each = "\${{ for svc in data.routeros_ip_services.base.services : svc.name => svc if svc.name != \"reverse-proxy\" }}";
            numbers = "\${each.key}";
            port = "\${each.value.port}";
            disabled = "\${!contains(${enabledServices}, each.key) && !(var.bootstrap && each.key == \"www\")}";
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
              l2mtu =
                if e.l2mtu != null then
                  e.l2mtu
                else if jumboPorts ? ${port} then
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

          routeros_ip_route = lib.optionalAttrs (inputs.gateway or null != null) {
            base_default = {
              depends_on = refs "routeros_ip_address" (lib.attrNames (inputs.ip_addresses or { }));
              dst_address = "0.0.0.0/0";
              inherit (inputs) gateway;
            };
          };

          # A device with the dns aspect manages its own resolver.
          routeros_ip_dns = lib.optionalAttrs (inputs ? dns_servers) {
            base.servers =
              if routerosDevice.aspect.routerosInputs ? dns then
                throw "RouterOS device ${routerosDevice.name}: dns_servers conflicts with its dns aspect"
              else
                inputs.dns_servers;
          };

          routeros_ip_dhcp_client =
            inputs.dhcp_clients or [ ]
            |> map (
              c:
              lib.nameValuePair "base_${c.interface}" (nonNull {
                depends_on = ethernetRefs ++ [ "routeros_interface_bridge.base" ];
                inherit (c) interface;
                use_peer_dns = c.use_peer_dns or true;
                use_peer_ntp = c.use_peer_ntp or true;
                script = c.script or null;
              })
            )
            |> lib.listToAttrs;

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

          routeros_system_user_group =
            lib.mapAttrs' (
              name: g:
              lib.nameValuePair "base_${name}" {
                inherit name;
                policy = g.policies;
              }
            ) routeros_groups
            // mktxpGroup;
          routeros_system_user =
            lib.mapAttrs' (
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
            ) users
            // perMktxpCluster (
              name: c: {
                name = "mktxp-${name}";
                group = "\${routeros_system_user_group.base_mktxp.name}";
                password = "\${random_password.base_mktxp_${name}.result}";
                address = config.den.fleet.networks.${c.network}.cidr;
              }
            );
          routeros_system_user_sshkeys = lib.mapAttrs' (
            key: k:
            lib.nameValuePair "base_${key}" {
              user = "\${routeros_system_user.base_${k.user}.name}";
              inherit (k) key;
            }
          ) sshKeys;

          random_password = perMktxpCluster (
            _: _: {
              length = 32;
              special = false;
            }
          );
          onepassword_item = perMktxpCluster (
            name: _: {
              vault = "\${data.onepassword_vault.base_mktxp_${name}.uuid}";
              title = "mktxp-${routerosDevice.name}";
              category = "secure_note";
              section = [
                {
                  label = "credentials";
                  field = [
                    {
                      label = "username";
                      type = "STRING";
                      value = "\${routeros_system_user.base_mktxp_${name}.name}";
                    }
                    {
                      label = "password";
                      type = "CONCEALED";
                      value = "\${random_password.base_mktxp_${name}.result}";
                    }
                  ];
                }
              ];
            }
          );
        };
      };
  };

  # nix run .#routeros-bootstrap <device> [ssh-user]: uploads the device's bootstrap.rsc,
  # its admin password filled in from 1Password, for an empty reset to run. scp logs in as
  # op_item_routeros's user (admin is disabled once managed); pass admin for a device that
  # isn't yet. Without an SSH key on the device, scp prompts for the password.
  perSystem =
    { pkgs, ... }:
    {
      packages.routeros-bootstrap = pkgs.writeShellApplication {
        name = "routeros-bootstrap";
        runtimeInputs = [
          pkgs.gnused
          pkgs.openssh
        ];
        text = ''
          device=''${1:?usage: routeros-bootstrap <device> [ssh-user]}
          user=''${2:-}

          case "$device" in
          ${
            config.den.routerosDevices
            |> lib.mapAttrsToList (
              name: device:
              let
                inherit (device.aspect.routerosInputs.base) inputs;
              in
              ''
                ${name})
                  template=${pkgs.writeText "bootstrap-${name}.rsc" (bootstrapOf device).script}
                  endpoint=${lib.escapeShellArg device.routerosEndpoint}
                  item_ref=${lib.escapeShellArg "op://${inputs.op_vault}/${inputs.op_item_routeros}"}
                  ;;
              ''
            )
            |> lib.concatStrings
          }
          *)
            echo "routeros-bootstrap: unknown device $device" >&2
            exit 1
            ;;
          esac

          umask 077
          dir=$(mktemp -d)
          trap 'rm -rf "$dir"' EXIT

          # A RouterOS string escapes \ " $ and ?.
          password=$(op read "$item_ref/password" | sed 's/[\\"$?]/\\&/g')
          if [[ -z $user ]]; then
            user=$(op read "$item_ref/username")
          fi
          script=$(<"$template")
          printf '%s\n' "''${script//@ADMIN_PASSWORD@/"$password"}" >"$dir/bootstrap.rsc"

          echo "==> Uploading bootstrap.rsc to $device ($endpoint)..."
          scp "$dir/bootstrap.rsc" "$user@$endpoint:bootstrap.rsc"

          echo "==> Then, on $device:"
          echo "    /system reset-configuration no-defaults=yes skip-backup=yes run-after-reset=bootstrap.rsc"
        '';
      };
    };
}
