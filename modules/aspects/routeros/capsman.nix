# CAPsMAN: the Wi-Fi of the cAP XR access points the device provisions.
{ lib, ... }:
let
  channels = {
    channel_6 = {
      name = "channel-6";
      width = "20mhz";
      frequency = [ "2437" ];
    };
    channel_11 = {
      name = "channel-11";
      width = "20mhz";
      frequency = [ "2462" ];
    };
    capxr0 = {
      name = "capxr0";
      width = "20/40/80mhz";
      frequency = [ "5500-5720" ];
      skip_dfs_channels = "10min-cac";
    };
    U-NII-1 = {
      name = "U-NII-1";
      width = "20/40/80mhz";
      frequency = [ "5180-5240" ];
      skip_dfs_channels = "10min-cac";
    };
    U-NII-2C = {
      name = "U-NII-2C";
      width = "20/40/80mhz";
      frequency = [ "5480-5720" ];
      skip_dfs_channels = "10min-cac";
    };
    capxr1 = {
      name = "capxr1";
      width = "20/40/80mhz";
      frequency = [ "5180-5340" ];
      skip_dfs_channels = "10min-cac";
    };
  };

  # Its 5 GHz radio also serves <ssid>-5Ghz.
  accessPoints = {
    capxr0 = {
      "2g" = "channel_6";
      "5g" = "U-NII-2C";
    };
    capxr1 = {
      "2g" = "channel_11";
      "5g" = "U-NII-1";
    };
  };

  ssid = "\${local.capsman_wifi_ssid}";

  configurations =
    accessPoints
    |> lib.concatMapAttrs (
      ap: bands: {
        "${ap}-2g" = {
          channel = bands."2g";
          tx_power = 10;
          inherit ssid;
        };
        "${ap}-5g" = {
          channel = bands."5g";
          tx_power = 23;
          inherit ssid;
        };
        "${ap}-5g-only" = {
          channel = bands."5g";
          tx_power = 23;
          ssid = "${ssid}-5Ghz";
        };
      }
    );

  provisionings =
    accessPoints
    |> lib.concatMapAttrs (
      ap: _: {
        "${ap}-2g" = {
          inherit ap;
          band = "2g";
          master = "${ap}-2g";
        };
        "${ap}-5g" = {
          inherit ap;
          band = "5g";
          master = "${ap}-5g";
          slaves = [ "${ap}-5g-only" ];
        };
      }
    );

  # The per-name resources these used to be; for their moved blocks.
  movedFrom =
    type: names:
    map (name: {
      from = "${type}.capsman_${name}";
      to = "${type}.capsman[\"${name}\"]";
    }) names;
in
{
  den.aspects.routeros.capsman.tofu =
    { routerosDevice, ... }:
    let
      inherit (routerosDevice.aspect.routerosInputs.capsman) inputs;
    in
    {
      data.onepassword_item.capsman_wifi = {
        vault = inputs.op_vault;
        title = inputs.op_item_wifi;
      };

      locals = {
        capsman_wifi_fields = "\${{ for field in flatten([for section in data.onepassword_item.capsman_wifi.section : section.field]) : field.label => field.value }}";
        capsman_wifi_ssid = ''''${local.capsman_wifi_fields["ssid"]}'';
        capsman_channels = lib.mapAttrs (_: c: { skip_dfs_channels = null; } // c) channels;
        capsman_passphrase_groups = lib.mapAttrs (_: g: {
          inherit (g) vlan_id;
          isolated = g.isolated or false;
        }) inputs.passphrase_groups;
        capsman_configurations = configurations;
        capsman_provisionings = lib.mapAttrs (_: p: { slaves = null; } // p) provisionings;
      };

      moved =
        movedFrom "routeros_wifi_channel" (lib.attrNames channels)
        ++ movedFrom "routeros_wifi_security_multi_passphrase" (lib.attrNames inputs.passphrase_groups)
        ++ movedFrom "routeros_wifi_configuration" (lib.attrNames configurations)
        ++ movedFrom "routeros_wifi_provisioning" (lib.attrNames provisionings);

      resource.routeros_wifi_capsman.capsman = {
        enabled = true;
        interfaces = inputs.capsman_interfaces;
        upgrade_policy = "suggest-same-version";
      };

      resource.routeros_wifi_channel.capsman = {
        for_each = "\${local.capsman_channels}";
        name = "\${each.value.name}";
        width = "\${each.value.width}";
        frequency = "\${each.value.frequency}";
        skip_dfs_channels = "\${each.value.skip_dfs_channels}";
      };

      resource.routeros_wifi_security_multi_passphrase.capsman = {
        for_each = "\${local.capsman_passphrase_groups}";
        group = ssid;
        vlan_id = "\${each.value.vlan_id}";
        isolation = "\${each.value.isolated}";
        passphrase = "\${local.capsman_wifi_fields[each.key]}";
      };

      resource.routeros_wifi_security.capsman_wpa2 = {
        depends_on = [ "routeros_wifi_security_multi_passphrase.capsman" ];
        name = "wpa2";
        authentication_types = [ "wpa2-psk" ];
        encryption = [ "ccmp" ];
        ft = true;
        ft_over_ds = true;
        ft_preserve_vlanid = true;
        disable_pmkid = true;
        connect_priority = "0/1";
        management_protection = "allowed";
        multi_passphrase_group = ssid;
      };

      resource.routeros_wifi_steering.capsman = {
        name = "default";
        rrm = true;
        wnm = true;
      };

      resource.routeros_wifi_datapath = {
        capsman_default = {
          name = "default";
          bridge = inputs.bridge_name;
        };
        capsman_lan = {
          name = "lan";
          bridge = "bridge1";
          vlan_id = 100;
        };
      };

      resource.routeros_wifi_configuration.capsman = {
        for_each = "\${local.capsman_configurations}";
        name = "\${each.key}";
        ssid = "\${each.value.ssid}";
        tx_power = "\${each.value.tx_power}";
        country = "Belgium";
        multicast_enhance = "enabled";
        dtim_period = 4;
        channel.config = "\${routeros_wifi_channel.capsman[each.value.channel].name}";
        datapath.config = "\${routeros_wifi_datapath.capsman_default.name}";
        security.config = "\${routeros_wifi_security.capsman_wpa2.name}";
        steering.config = "\${routeros_wifi_steering.capsman.name}";
      };

      resource.routeros_wifi_provisioning.capsman = {
        for_each = "\${local.capsman_provisionings}";
        identity_regexp = "\${each.value.ap}";
        name_format = "wifi\${each.value.band}-%I";
        action = "create-dynamic-enabled";
        supported_bands = [ "\${each.value.band == \"2g\" ? \"2\" : \"5\"}ghz-ax" ];
        master_configuration = "\${routeros_wifi_configuration.capsman[each.value.master].name}";
        slave_configurations = "\${each.value.slaves == null ? null : [for s in each.value.slaves : routeros_wifi_configuration.capsman[s].name]}";
      };
    };
}
