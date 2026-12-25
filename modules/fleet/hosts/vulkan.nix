# vulkan: kid's AMD gaming desktop, on btrfs with a wiped root.
{
  config,
  inputs,
  den,
  lib,
  withSystem,
  ...
}:
let
  # Named workspaces come first in Umbriel's dynamic mode, so a trailing "0" needs a fixed list.
  umbrielWorkspaces = map toString (lib.range 1 9) ++ [ "0" ];
in
{
  flake-file.inputs = {
    nixos-hardware.url = "github:nixos/nixos-hardware";
    # Vulkan layer adding frame generation to any game (`vkframegen %command%` in Steam).
    vkframegen = {
      url = "github:cecton/vkframegen";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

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
      { config, pkgs, ... }:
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

        environment.systemPackages = [
          (withSystem pkgs.stdenv.hostPlatform.system (
            { inputs', ... }:
            # The layer's panic messages embed paths into the Rust toolchain and the vendored crates,
            # which would keep ~3 GiB of build inputs in the runtime closure (cecton/vkframegen#1).
            inputs'.vkframegen.packages.default.overrideAttrs (old: {
              nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.removeReferencesTo ];
              postFixup = ''
                so=$out/share/vulkan/explicit_layer.d/libvkframegen.so
                grep -aoE "$NIX_STORE/[a-z0-9]{32}-vkframegen-vendor" "$so" | sort -u \
                  | xargs -r -I{} remove-references-to -t {} "$so"
                remove-references-to ${lib.concatMapStringsSep " " (p: "-t ${p}") old.nativeBuildInputs} "$so"
              '';
            })
          ))
        ];

        services.smartd.enable = true;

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
        output."DP-3" = {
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
