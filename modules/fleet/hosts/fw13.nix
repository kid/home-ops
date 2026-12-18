# fw13: kid's Framework 13 laptop.
{
  config,
  inputs,
  lib,
  den,
  ...
}:
let
  # Named workspaces come first in Umbriel's dynamic mode, so a trailing "0" needs a fixed list.
  umbrielWorkspaces = map toString (lib.range 1 9) ++ [ "0" ];
in
{
  flake-file.inputs.lanzaboote = {
    url = "github:nix-community/lanzaboote/v1.1.0";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.hosts.x86_64-linux.fw13 = {
    system-access-groups = [ "admins" ];
    settings.system.disk.btrfs = {
      device = "/dev/disk/by-id/nvme-SHPP41-2000GM_ASD9N54741120A36G_1";
      partitionName = "nixos";
      subvolumePrefix = "/";
      persistSubvolume = "persist/system";
    };
  };

  den.devices.fw13.interfaces = [
    {
      network = "Trusted";
      hostNum = 21;
      mac = "40:d1:33:cd:0a:fa";
      wifi = true;
    }
  ];

  fleet.colmena.deployment.fw13 = {
    targetHost = config.den.devices.fw13.address;
    allowLocalDeployment = true;
  };

  den.aspects.fw13 = {
    includes = with den.aspects; [
      den.batteries.hostname
      profiles.desktop
      system.disk.btrfs
      system.impermanence
      system.logs
      home.shell.atuin.sync
    ];

    persist.directories = [
      "/etc/NetworkManager/system-connections"
      "/var/lib/iwd"
    ];

    homeManager = {
      programs.plasma.input.touchpads = [
        {
          vendorId = "093A";
          productId = "0274";
          name = "PIXA3854:00 093A:0274 Touchpad";
          naturalScroll = true;
          tapToClick = false;
          rightClickMethod = "twoFingers";
          middleButtonEmulation = true;
        }
      ];

      stylix.fonts.sizes.terminal = 10;

      programs.noctalia.settings.idle.behavior.suspend = {
        timeout = 900;
        action = "lock_and_suspend";
      };

      programs.umbriel.settings = {
        input.touchpad = {
          natural_scroll = true;
          tap = false;
          click_method = "clickfinger";
        };
        output."eDP-1" = {
          scale = 1.5;
          workspaces = umbrielWorkspaces;
        };
        output."DP-2" = {
          vrr = "fullscreen";
          workspaces = umbrielWorkspaces;
        };
      };
    };

    nixos =
      { config, pkgs, ... }:
      {
        imports = [
          inputs.nixos-hardware.nixosModules.framework-amd-ai-300-series
          inputs.lanzaboote.nixosModules.lanzaboote
          inputs.sops-nix.nixosModules.sops
        ];

        # Installed before 26.05.
        system.stateVersion = "25.05";

        users.privilegedGroups = [
          "networkmanager"
          "uinput"
        ];

        environment = {
          systemPackages = lib.mkAfter (
            with pkgs;
            [
              fw-ectool
              config.boot.kernelPackages.cpupower
              sbctl
            ]
          );
        };

        networking = {
          useNetworkd = lib.mkForce false;
          networkmanager.enable = lib.mkForce true;
          networkmanager.wifi.backend = "iwd";
          wireless.iwd.enable = true;

          networkmanager.ensureProfiles = {
            environmentFiles = [ config.sops.templates."wg-home.env".path ];
            profiles.wg-home = {
              connection = {
                id = "wg-home";
                type = "wireguard";
                interface-name = "wg-home";
                autoconnect = "false";
              };
              wireguard.private-key = "$WG_HOME_PRIVATE_KEY";
              "wireguard-peer.XTeAOsV/K63SfrU6obArOj2dIfItwPyr2i/2vrEQygo=" = {
                endpoint = "vpn.home.kidibox.net:51820";
                allowed-ips = "10.0.0.0/16;10.99.0.0/16;";
                persistent-keepalive = "25";
                # 0: stored in the profile.
                preshared-key = "$WG_HOME_PSK";
                preshared-key-flags = "0";
              };
              ipv4 = {
                method = "manual";
                address1 = "10.0.90.2/32";
                dns = "10.0.90.1;";
                dns-search = "~kidibox.net;";
                never-default = "true";
              };
              ipv6.method = "disabled";
            };
          };
        };

        sops = {
          secrets.wg-home-private-key = {
            sopsFile = ../../../secrets/hosts/fw13/wg-home-private-key.sops;
            format = "binary";
          };
          secrets.wg-home-psk = {
            sopsFile = ../../../secrets/hosts/fw13/wg-home-psk.sops;
            format = "binary";
          };
          templates."wg-home.env".content = ''
            WG_HOME_PRIVATE_KEY=${config.sops.placeholder.wg-home-private-key}
            WG_HOME_PSK=${config.sops.placeholder.wg-home-psk}
          '';
        };

        nix = {
          registry =
            (lib.mapAttrs (_: flake: { inherit flake; }) (
              lib.filterAttrs (name: value: lib.types.isType "flake" value && name != "self") inputs
            ))
            // {
              nixpkgs = lib.mkForce { flake = inputs.nixpkgs; };
            };

          settings = {
            extra-platforms = config.boot.binfmt.emulatedSystems;
          };
        };

        services = {
          displayManager = {
            autoLogin = {
              enable = false;
              user = "kid";
            };
            noctalia-greeter = {
              passwordlessSyncUsers = [ "kid" ];
              settings.user.default = "kid";
            };
          };
        };

        boot = {
          lanzaboote = {
            enable = true;
            pkiBundle = "/var/lib/sbctl";
          };

          # Match the firmware's 60 Hz mode so amdgpu takes over without a modeset.
          kernelParams = [ "video=eDP-1:2880x1920@60" ];

          # The world domain (00) until iwlwifi learns BE from an AP's country element.
          extraModprobeConfig = ''
            options cfg80211 ieee80211_regdom="BE"
            options snd_hda_intel power_save=1
          '';

          # powertop's tunables beyond system.workstation's, minus power-profiles-daemon's (EPP,
          # amdgpu panel power savings) and the ones already at its target (KSM batch, Wi-Fi power save).
          kernel.sysctl = {
            "kernel.sched_autogroup_enabled" = 0;
            "net.core.default_qdisc" = "fq";
            "vm.dirty_ratio" = 50;
          };

          loader.systemd-boot.enable = lib.mkForce false;
        };

        hardware = {
          uinput.enable = true;
          sensor.iio.enable = true;
        };

        systemd.tmpfiles.rules = [
          "w /sys/kernel/mm/transparent_hugepage/khugepaged/scan_sleep_millisecs - - - - 30000"
          "w /sys/devices/virtual/graphics/fbcon/cursor_blink - - - - 0"
        ];

        # Runtime PM everywhere, except the AX210 and its root port: a suspended port can't
        # rediscover the card after the resume hook below removes it.
        services.udev.extraRules = ''
          ACTION=="add", SUBSYSTEM=="pci", ATTR{power/control}="auto"
          ACTION=="add", SUBSYSTEM=="pci", KERNEL=="0000:00:02.3|0000:c0:00.0", ATTR{power/control}="on"
          ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{power/control}="auto"
        '';

        # The AX210's PCIe link (root port 00:02.3) sometimes fails to retrain on resume, leaving
        # the card reading all ones until a reboot. Drop it, reset the link and rescan.
        powerManagement.resumeCommands = ''
          port=/sys/bus/pci/devices/0000:00:02.3
          wifi=$port/0000:c0:00.0
          if [ ! -e "$wifi" ] || [ "$(od -An -tx2 -N2 "$wifi/config" | tr -d ' ')" = ffff ]; then
            echo "AX210 unreachable after resume, resetting its PCIe link"
            if [ -e "$wifi" ]; then echo 1 > "$wifi/remove"; fi
            echo 1 > "$port/reset_subordinate" || echo "secondary bus reset failed"
            echo 1 > "$port/rescan"
            echo "AX210 vendor id after rescan: $(od -An -tx2 -N2 "$wifi/config" 2>&1 | tr -d ' ')"
          fi
        '';
      };
  };
}
