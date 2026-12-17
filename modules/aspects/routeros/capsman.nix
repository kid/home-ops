# CAPsMAN: the Wi-Fi of the cAP XR access points the device provisions.
{ lib, ... }:
let
  # Set on each configuration, not as /interface/wifi/channel profiles: the
  # provider writes a referenced profile's values back onto the configuration,
  # where they then override the profile.
  accessPoints = {
    capxr0 = {
      "2g" = {
        width = "20mhz";
        frequency = "2437";
      };
      # Ends at 5640: the 80 MHz block 132-144 includes channel 144, not allowed in BE.
      "5g" = {
        width = "20/40/80mhz";
        frequency = "5500-5640";
        skip_dfs_channels = "10min-cac";
      };
    };
    capxr1 = {
      "2g" = {
        width = "20mhz";
        frequency = "2462";
      };
      "5g" = {
        width = "20/40/80mhz";
        frequency = "5180-5240";
        skip_dfs_channels = "10min-cac";
      };
    };
  };

  txPower = {
    "2g" = 10;
    "5g" = 23;
  };

  ssid = "\${local.capsman_wifi_ssid}";

  radios =
    accessPoints
    |> lib.concatMapAttrs (
      ap: bands:
      lib.mapAttrs' (band: channel: lib.nameValuePair "${ap}-${band}" { inherit ap band channel; }) bands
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
        capsman_passphrase_groups = lib.mapAttrs (_: g: {
          inherit (g) vlan_id;
          isolated = g.isolated or false;
        }) inputs.passphrase_groups;
        capsman_radios = radios |> lib.mapAttrs (_: r: r // { tx_power = txPower.${r.band}; });
      };

      resource.routeros_wifi_capsman.capsman = {
        enabled = true;
        interfaces = inputs.capsman_interfaces;
        upgrade_policy = "suggest-same-version";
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
        for_each = "\${local.capsman_radios}";
        name = "\${each.key}";
        inherit ssid;
        tx_power = "\${each.value.tx_power}";
        country = "Belgium";
        multicast_enhance = "enabled";
        dtim_period = 4;
        channel = "\${each.value.channel}";
        datapath.config = "\${routeros_wifi_datapath.capsman_default.name}";
        security.config = "\${routeros_wifi_security.capsman_wpa2.name}";
        steering.config = "\${routeros_wifi_steering.capsman.name}";
      };

      resource.routeros_wifi_provisioning.capsman = {
        for_each = "\${local.capsman_radios}";
        identity_regexp = "\${each.value.ap}";
        name_format = "wifi\${each.value.band}-%I";
        action = "create-dynamic-enabled";
        supported_bands = [ "\${each.value.band == \"2g\" ? \"2\" : \"5\"}ghz-ax" ];
        master_configuration = "\${routeros_wifi_configuration.capsman[each.key].name}";
      };
    };
}
