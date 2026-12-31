# vulkan: kid's AMD gaming desktop, on btrfs with a wiped root.
{
  config,
  inputs,
  den,
  lib,
  ...
}:
let
  # Named workspaces come first in Umbriel's dynamic mode, so a trailing "0" needs a fixed list.
  umbrielWorkspaces = map toString (lib.range 1 9) ++ [ "0" ];
in
{
  flake-file.inputs.nixos-hardware.url = "github:nixos/nixos-hardware";

  den.hosts.x86_64-linux.vulkan = {
    system-access-groups = [ "admins" ];
    settings.system.disk.btrfs = {
      device = "/dev/disk/by-id/nvme-WD_BLACK_SN8100_2000GB_25264U800487";
      partitionName = "NIXOS";
      subvolumePrefix = "@/";
    };
  };

  den.devices.vulkan.interfaces = [
    {
      network = "Trusted";
      hostNum = 20;
      mac = "10:ff:e0:8a:b8:cc";
    }
    {
      network = "Management";
      hostNum = 20;
      mac = "10:ff:e0:8a:b8:cc";
      tagged = true;
    }
  ];

  den.aspects.vulkan = {
    includes = with den.aspects; [
      den.batteries.hostname
      profiles.desktop
      system.disk.btrfs
      system.impermanence
      system.logs
      system.base.network
      dev.libvirt
      dev.docker
      system.hardware.razer
      system.hardware.openrgb
      games.helldivers2
      home.shell.atuin.sync
    ];

    nixos =
      { config, ... }:
      {
        imports = [
          inputs.sops-nix.nixosModules.sops
        ]
        ++ (with inputs.nixos-hardware.nixosModules; [
          common-pc
          common-pc-ssd
          common-cpu-amd
          common-cpu-amd-pstate
          common-gpu-amd
        ]);

        system.stateVersion = "22.11";

        programs.gamescope.args = lib.mkAfter [
          "-W"
          "3840"
          "-H"
          "2160"
          "-r"
          "138"
          "-f"
          "--adaptive-sync"
          "--force-grab-cursor"
          "--hdr-enabled"
          "--mango"
        ];

        services.smartd.enable = true;

        hardware.xone.enable = true;

        # xone 0.5.8 doesn't build on Linux 7.4; drop once nixpkgs ships >= 0.6.0 (NixOS/nixpkgs#606604).
        nixpkgs.overlays = [
          (final: prev: {
            linuxPackages_latest = prev.linuxPackages_latest.extend (
              _: kprev: {
                xone = kprev.xone.overrideAttrs (old: {
                  patches = (old.patches or [ ]) ++ [
                    (final.fetchpatch {
                      name = "xone-linux-7.4-snd_card_free_on_error.patch";
                      url = "https://github.com/dlundqvist/xone/commit/4ec0b748f0fcc2a317fc3a3ef765fb70be50bd20.patch";
                      hash = "sha256-7GOOeDZ1pHhiHT5ufAhUtjuQfnA9V9H1z3TSgYUeCIk=";
                    })
                  ];
                });
              }
            );
          })
        ];

        boot = {
          kernelParams = lib.mkAfter (
            [ "boot.shell_on_fail" ]
            # HDMI 2.1 FRL is disabled by default before 7.4.
            ++ lib.optional (lib.versionOlder (lib.versions.majorMinor config.boot.kernelPackages.kernel.version) "7.4") "amdgpu.dcfeaturemask=0x402"
          );

          binfmt.emulatedSystems = [ "aarch64-linux" ];

          loader.systemd-boot.windows."11".efiDeviceHandle = "HD0b";
        };
      };

    homeManager = {
      programs.umbriel.settings = {
        # Keyed by monitor identity so the settings follow it between DP and HDMI.
        output."Philips Consumer Electronics Company PHL 42M2N8900 UHB2321005469" = {
          mode = "3840x2160@138";
          hdr = "on";
          bit_depth = 10;
          vrr = "fullscreen";
          tearing = true;
          workspaces = umbrielWorkspaces;
        };
      };

      programs.plasma.powerdevil.AC = {
        autoSuspend.action = "nothing";
        dimDisplay.enable = false;
        turnOffDisplay.idleTimeout = "never";
      };

      home.sessionVariables = {
        PROTON_FSR4_RDNA3_UPGRADE = "1";
        PROTON_USE_OPTISCALER = "1";
      };
    };
  };

  fleet.colmena.deployment.vulkan = {
    targetHost = config.den.devices.vulkan.address;
    allowLocalDeployment = true;
  };
}
