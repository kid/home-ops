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
          "realtime"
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

        security = {
          pam.loginLimits = [
            {
              domain = "@realtime";
              type = "-";
              item = "rtprio";
              value = 98;
            }
            {
              domain = "@realtime";
              type = "-";
              item = "memlock";
              value = "unlimited";
            }
            {
              domain = "@realtime";
              type = "-";
              item = "nice";
              value = -11;
            }
          ];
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

          udev.extraRules = ''
            KERNEL=="cpu_dma_latency", GROUP="realtime"
          '';

        };

        boot = {
          lanzaboote = {
            enable = true;
            pkiBundle = "/var/lib/sbctl";
          };

          # Match the firmware's 60 Hz mode so amdgpu takes over without a modeset.
          kernelParams = [ "video=eDP-1:2880x1920@60" ];

          loader.systemd-boot.enable = lib.mkForce false;
        };

        hardware = {
          uinput.enable = true;
          sensor.iio.enable = true;
        };

        powerManagement.powertop.enable = true;
      };
  };
}
