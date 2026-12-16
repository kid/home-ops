# CAPsMAN: the Wi-Fi of the cAP XR access points the device provisions.
{ lib, ... }:
let
  # Its 5 GHz radio also serves <ssid>-5Ghz.
  accessPoints = {
    capxr0 = {
      "2g" = {
        width = "20mhz";
        frequency = [ "2437" ];
      };
      # Ends at 5640: the 80 MHz block 132-144 includes channel 144, not allowed in BE.
      "5g" = {
        width = "20/40/80mhz";
        frequency = [ "5500-5640" ];
        skip_dfs_channels = "10min-cac";
      };
    };
    capxr1 = {
      "2g" = {
        width = "20mhz";
        frequency = [ "2462" ];
      };
      "5g" = {
        width = "20/40/80mhz";
        frequency = [ "5180-5240" ];
        skip_dfs_channels = "10min-cac";
      };
    };
  };

  # One per radio, named <ap>-<band> like its configuration.
  channels =
    accessPoints
    |> lib.concatMapAttrs (
      ap: bands:
      lib.mapAttrs' (
        band: channel: lib.nameValuePair "${ap}-${band}" (channel // { name = "${ap}-${band}"; })
      ) bands
    );

  ssid = "\${local.capsman_wifi_ssid}";

  configurations =
    accessPoints
    |> lib.concatMapAttrs (
      ap: _: {
        "${ap}-2g" = {
          channel = "${ap}-2g";
          tx_power = 10;
          inherit ssid;
        };
        "${ap}-5g" = {
          channel = "${ap}-5g";
          tx_power = 23;
          inherit ssid;
        };
        "${ap}-5g-only" = {
          channel = "${ap}-5g";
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

      # The band-named channels these were; drop once applied.
      moved =
        {
          channel_6 = "capxr0-2g";
          channel_11 = "capxr1-2g";
          U-NII-1 = "capxr1-5g";
          U-NII-2C = "capxr0-5g";
        }
        |> lib.mapAttrsToList (
          from: to: {
            from = "routeros_wifi_channel.capsman[\"${from}\"]";
            to = "routeros_wifi_channel.capsman[\"${to}\"]";
          }
        );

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
