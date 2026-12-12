# Razer Basilisk V3 Pro through openrazer, forced into driver mode so its clutch button reaches xremap.
_: {
  den.aspects.system.hardware.razer = {
    nixos =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        cfg = config.hardware.openrazer;
        toPyBool = b: if b then "True" else "False";

        # The daemon keys per-device settings by serial. It sometimes reads an
        # empty serial while the mouse wakes and invents UNKNOWN_<vid><pid>_<n>
        # instead, so list every identity it can resolve to.
        serials = [ "PM2552H33301086" ] ++ map (n: "UNKNOWN_153200CD_000${toString n}") (lib.range 0 3);

        razerConf = pkgs.writeText "razer.conf" ''
          [General]
          verbose_logging = ${toPyBool cfg.verboseLogging}

          [Startup]
          sync_effects_enabled = ${toPyBool cfg.syncEffectsEnabled}
          devices_off_on_screensaver = ${toPyBool cfg.devicesOffOnScreensaver}
          battery_notifier = ${toPyBool cfg.batteryNotifier.enable}
          battery_notifier_freq = ${toString cfg.batteryNotifier.frequency}
          battery_notifier_percent = ${toString cfg.batteryNotifier.percentage}

          [Statistics]
          key_statistics = ${toPyBool cfg.keyStatistics}
          ${lib.concatMapStrings (s: ''

            [Device:${s}]
            driver_mode = True
          '') serials}
        '';
      in
      {
        # The openrazer module's `users` option only joins the openrazer group.
        users.privilegedGroups = [ "openrazer" ];

        hardware.openrazer = {
          enable = true;
        };

        environment.systemPackages = with pkgs; [
          polychromatic
          razer-cli
        ];

        # Driver mode forwards the clutch button (BTN_TASK) as an input event.
        # The NixOS module's razer.conf has no Device sections, so use ours.
        systemd.user.services.openrazer-daemon.serviceConfig.ExecStart =
          lib.mkForce "${cfg.packages.daemon}/bin/openrazer-daemon --config ${razerConf} --foreground";
      };
  };
}
