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

        # Keyed by user and key, so removing one key leaves the others alone.
        sshKeys =
          users
          |> lib.concatMapAttrs (
            user: u:
            lib.imap0 (
              i: key:
              lib.nameValuePair "${user}-${builtins.hashString "sha256" key |> lib.substring 0 8}" {
                inherit user key;
                positionKey = "${user}_${toString i}";
              }
            ) u.ssh_keys
            |> lib.listToAttrs
          );

        staticLeases =
          dhcpServers
          |> lib.concatMapAttrs (
            server: _:
            (inputs.dhcp_static_leases or { }).${server} or [ ]
            |> map (lease: lib.nameValuePair "${server}/${lease.mac}" (lease // { inherit server; }))
            |> lib.listToAttrs
          );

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

        # From the per-instance resources these were; drop once every stack is applied.
        movedBase =
          type: pairs:
          lib.mapAttrsToList (old: new: {
            from = "${type}.base_${old}";
            to = "${type}.base[\"${new}\"]";
          }) pairs;
        sameKeys = names: lib.genAttrs names lib.id;
        moved =
          movedBase "routeros_interface_ethernet" (sameKeys (lib.attrNames ethernets))
          ++ movedBase "routeros_interface_bridge_port" (sameKeys (lib.attrNames bridgePorts))
          ++ movedBase "routeros_interface_vlan" (sameKeys (lib.attrNames vlans))
          ++ movedBase "routeros_interface_bridge_vlan" (sameKeys (map toString vlanIds))
          ++ movedBase "routeros_interface_list" (sameKeys interfaceLists)
          ++ movedBase "routeros_interface_list_member" (
            sameKeys (map (m: "${m.list}-${m.interface}") listMembers)
          )
          ++ movedBase "routeros_ip_address" (sameKeys (lib.attrNames (inputs.ip_addresses or { })))
          ++ movedBase "routeros_ip_dhcp_client" (
            sameKeys (map (c: c.interface) (inputs.dhcp_clients or [ ]))
          )
          ++
            lib.concatMap
              (type: movedBase type (lib.mapAttrs' (s: _: lib.nameValuePair "dhcp_${s}" s) dhcpServers))
              [
                "routeros_ip_pool"
                "routeros_ip_dhcp_server_network"
                "routeros_ip_dhcp_server"
              ]
          ++ movedBase "routeros_ip_dhcp_server_lease" (
            lib.mapAttrs' (
              key: l: lib.nameValuePair "dhcp_${l.server}_${lib.replaceStrings [ ":" ] [ "_" ] l.mac}" key
            ) staticLeases
          )
          ++ movedBase "routeros_system_user_group" (sameKeys (lib.attrNames routeros_groups))
          ++ movedBase "routeros_system_user" (sameKeys (lib.attrNames users))
          ++ movedBase "routeros_system_user_sshkeys" (
            lib.mapAttrs' (key: k: lib.nameValuePair k.positionKey key) sshKeys
          )
          ++
            lib.concatMap
              (
                type:
                lib.mapAttrsToList (name: _: {
                  from = "${type}.base_mktxp_${name}";
                  to = "${type}.base_mktxp[\"${name}\"]";
                }) mktxpClusters
              )
              [
                "routeros_system_user"
                "random_password"
                "onepassword_item"
              ];
      in
      {
        # For the first apply after an empty reset that ran the device's bootstrap.rsc: admin,
        # over plain HTTP on its bootstrap address, both left enabled. The next apply,
        # through op_item_routeros, disables them.
        variable.bootstrap = {
          type = "bool";
          default = false;
        };

        data.onepassword_vault.base_mktxp = {
          for_each = "\${local.base_mktxp_clusters}";
          name = "\${each.value.vault}";
        };

        data.onepassword_item = {
          routeros = {
            vault = inputs.op_vault;
            title = inputs.op_item_routeros;
          };
          base_user = {
            for_each = "\${local.base_user_items}";
            vault = inputs.op_vault;
            title = "\${each.value}";
          };
        };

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
            to = "routeros_system_user.base[\"admin\"]";
            id = "name=admin";
          }
        ]
        ++ bootstrap.imports;

        inherit moved;

        data.routeros_interfaces.base = { };
        data.routeros_ip_services.base.filter.dynamic = "false";

        # Every object carries every field, null when unset, so for_each sees one type.
        locals = {
          # The bridge takes its first port's MAC, so it keeps it across reboots.
          base_bridge_macs = "\${[for _, ifce in data.routeros_interfaces.base.interfaces : ifce.mac_address if contains(${builtins.toJSON (lib.attrNames bridgePorts)}, ifce.default_name)]}";

          base_ethernets = lib.mapAttrs (port: e: {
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
          }) ethernets;

          base_bridge_ports = lib.mapAttrs (_: e: {
            inherit (e) comment;
            pvid = e.untagged;
            frame_types =
              if e.untagged != null && e.tagged != [ ] then
                "admit-all"
              else if e.untagged != null then
                "admit-only-untagged-and-priority-tagged"
              else
                "admit-only-vlan-tagged";
          }) bridgePorts;

          base_vlans = lib.mapAttrs (_: v: {
            inherit (v) name vlan_id;
            mtu = toString v.mtu;
          }) vlans;

          # The bridge itself is tagged on every VLAN; added in the resource.
          base_bridge_vlans =
            vlanIds
            |> map (
              id:
              lib.nameValuePair (toString id) {
                tagged = lib.attrNames (lib.filterAttrs (_: e: lib.elem id e.tagged) ethernets);
                untagged = lib.attrNames (lib.filterAttrs (_: e: e.untagged == id) ethernets);
              }
            )
            |> lib.listToAttrs;

          base_list_members =
            listMembers |> map (m: lib.nameValuePair "${m.list}-${m.interface}" m) |> lib.listToAttrs;

          base_ip_addresses = inputs.ip_addresses or { };

          base_dhcp_clients =
            inputs.dhcp_clients or [ ]
            |> map (
              c:
              lib.nameValuePair c.interface {
                use_peer_dns = c.use_peer_dns or true;
                use_peer_ntp = c.use_peer_ntp or true;
                script = c.script or null;
              }
            )
            |> lib.listToAttrs;

          base_dhcp_servers = lib.mapAttrs (_: s: {
            inherit (s) cidr;
            ranges = s.dhcp_pool or [ "\${cidrhost(\"${s.cidr}\", 200)}-\${cidrhost(\"${s.cidr}\", 254)}" ];
            domain = s.domain or null;
            gateway = s.gateway or null;
            ntp_servers = s.ntp_servers or null;
            dns_servers = s.dns_servers or null;
            dns_none = (s.dns_servers or [ ]) == [ ];
          }) dhcpServers;

          base_dhcp_leases = lib.mapAttrs (_: l: {
            inherit (l) server address mac;
            comment = l.name;
          }) staticLeases;

          base_user_groups = lib.mapAttrs (_: g: g.policies) routeros_groups;

          base_users = lib.mapAttrs (_: u: {
            inherit (u) group comment disabled;
          }) users;
          # Users left without a password (and so blank) have no item.
          base_user_items =
            users |> lib.filterAttrs (_: u: u.password_item != null) |> lib.mapAttrs (_: u: u.password_item);

          base_ssh_keys = lib.mapAttrs (_: k: { inherit (k) user key; }) sshKeys;

          base_mktxp_clusters = lib.mapAttrs (_: c: {
            vault = c.secrets.onepasswordVault;
            address = config.den.fleet.networks.${c.network}.cidr;
          }) mktxpClusters;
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
            depends_on = [ "routeros_interface_list.base" ];
            allowed_interface_list = inputs.mgmt_interface_list or "all";
          };
          routeros_tool_mac_server_winbox.base = {
            depends_on = [ "routeros_interface_list.base" ];
            allowed_interface_list = inputs.mgmt_interface_list or "all";
          };
          routeros_ip_neighbor_discovery_settings.base = {
            depends_on = [ "routeros_interface_list.base" ];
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

          routeros_interface_ethernet.base = {
            for_each = "\${local.base_ethernets}";
            factory_name = "\${each.key}";
            name = "\${each.value.name}";
            comment = "\${each.value.comment}";
            mtu = "\${each.value.mtu}";
            l2mtu = "\${each.value.l2mtu}";
          };

          routeros_interface_bridge_port.base = {
            for_each = "\${local.base_bridge_ports}";
            inherit bridge;
            interface = "\${each.key}";
            comment = "\${each.value.comment}";
            pvid = "\${each.value.pvid}";
            frame_types = "\${each.value.frame_types}";
          };

          routeros_interface_vlan.base = {
            for_each = "\${local.base_vlans}";
            interface = bridge;
            name = "\${each.value.name}";
            vlan_id = "\${each.value.vlan_id}";
            mtu = "\${each.value.mtu}";
          };

          routeros_interface_bridge_vlan.base = {
            for_each = "\${local.base_bridge_vlans}";
            inherit bridge;
            vlan_ids = [ "\${each.key}" ];
            tagged = "\${concat([routeros_interface_bridge.base.name], each.value.tagged)}";
            untagged = "\${each.value.untagged}";
          };

          routeros_interface_list.base = {
            for_each = "\${toset(${builtins.toJSON interfaceLists})}";
            name = "\${each.key}";
          };
          routeros_interface_list_member.base = {
            for_each = "\${local.base_list_members}";
            depends_on = [
              "routeros_interface_list.base"
              "routeros_interface_ethernet.base"
              "routeros_interface_vlan.base"
            ];
            interface = "\${each.value.interface}";
            list = "\${each.value.list}";
          };

          routeros_ip_address.base = {
            for_each = "\${local.base_ip_addresses}";
            depends_on = [
              "routeros_interface_ethernet.base"
              "routeros_interface_vlan.base"
            ];
            interface = "\${each.key}";
            address = "\${each.value}";
          };

          routeros_ip_route = lib.optionalAttrs (inputs.gateway or null != null) {
            base_default = {
              depends_on = [ "routeros_ip_address.base" ];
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

          routeros_ip_dhcp_client.base = {
            for_each = "\${local.base_dhcp_clients}";
            depends_on = [
              "routeros_interface_ethernet.base"
              "routeros_interface_vlan.base"
              "routeros_interface_bridge.base"
            ];
            interface = "\${each.key}";
            use_peer_dns = "\${each.value.use_peer_dns}";
            use_peer_ntp = "\${each.value.use_peer_ntp}";
            script = "\${each.value.script}";
          };

          routeros_ip_pool.base = {
            for_each = "\${local.base_dhcp_servers}";
            depends_on = [ "routeros_ip_address.base" ];
            comment = "\${each.key} DHCP Pool";
            name = "\${each.key}-dhcp-pool";
            ranges = "\${each.value.ranges}";
          };
          routeros_ip_dhcp_server_network.base = {
            for_each = "\${local.base_dhcp_servers}";
            depends_on = [ "routeros_ip_address.base" ];
            comment = "\${each.key} DHCP Network";
            address = "\${each.value.cidr}";
            domain = "\${each.value.domain}";
            gateway = "\${each.value.gateway}";
            ntp_server = "\${each.value.ntp_servers}";
            dns_server = "\${each.value.dns_servers}";
            dns_none = "\${each.value.dns_none}";
          };
          routeros_ip_dhcp_server.base = {
            for_each = "\${local.base_dhcp_servers}";
            depends_on = [ "routeros_ip_address.base" ];
            comment = "\${each.key} DHCP Server";
            name = "\${each.key}";
            interface = "\${each.key}";
            address_pool = "\${routeros_ip_pool.base[each.key].name}";
            client_mac_limit = 1;
            conflict_detection = false;
            dynamic_lease_identifiers = "client-mac,client-id";
            lease_time = "1d";
          };
          routeros_ip_dhcp_server_lease.base = {
            for_each = "\${local.base_dhcp_leases}";
            server = "\${routeros_ip_dhcp_server.base[each.value.server].name}";
            address = "\${each.value.address}";
            mac_address = "\${each.value.mac}";
            comment = "\${each.value.comment}";
          };

          routeros_system_user_group = {
            base = {
              for_each = "\${local.base_user_groups}";
              name = "\${each.key}";
              policy = "\${each.value}";
            };
          }
          // lib.optionalAttrs (mktxpClusters != { }) {
            base_mktxp = {
              name = "mktxp";
              policy = [
                "api"
                "read"
              ];
            };
          };
          routeros_system_user = {
            base = {
              for_each = "\${local.base_users}";
              depends_on = [ "routeros_system_user_group.base" ];
              name = "\${each.key}";
              # Left unset (and so blank) for a user without an item.
              password = "\${try(data.onepassword_item.base_user[each.key].password, null)}";
              group = "\${each.value.group}";
              comment = "\${each.value.comment}";
              disabled = "\${each.value.disabled}";
              lifecycle.prevent_destroy = true;
            };
          }
          // lib.optionalAttrs (mktxpClusters != { }) {
            base_mktxp = {
              for_each = "\${local.base_mktxp_clusters}";
              name = "mktxp-\${each.key}";
              group = "\${routeros_system_user_group.base_mktxp.name}";
              password = "\${random_password.base_mktxp[each.key].result}";
              address = "\${each.value.address}";
            };
          };
          routeros_system_user_sshkeys.base = {
            for_each = "\${local.base_ssh_keys}";
            user = "\${routeros_system_user.base[each.value.user].name}";
            key = "\${each.value.key}";
          };

          random_password.base_mktxp = {
            for_each = "\${local.base_mktxp_clusters}";
            length = 32;
            special = false;
          };
          onepassword_item.base_mktxp = {
            for_each = "\${local.base_mktxp_clusters}";
            vault = "\${data.onepassword_vault.base_mktxp[each.key].uuid}";
            title = "mktxp-${routerosDevice.name}";
            category = "secure_note";
            section = [
              {
                label = "credentials";
                field = [
                  {
                    label = "username";
                    type = "STRING";
                    value = "\${routeros_system_user.base_mktxp[each.key].name}";
                  }
                  {
                    label = "password";
                    type = "CONCEALED";
                    value = "\${random_password.base_mktxp[each.key].result}";
                  }
                ];
              }
            ];
          };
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
