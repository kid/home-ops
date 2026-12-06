# vulkan: kid's AMD gaming desktop, on btrfs with a wiped root.
{
  config,
  inputs,
  den,
  lib,
  ...
}:
let
  # Fixed Umbriel workspaces: Mod+1..9 map to "1".."9", Mod+0 to "0" (games).
  # Umbriel puts named workspaces first in dynamic mode, so a trailing one needs a fixed list.
  umbrielWorkspaces = map toString (lib.range 1 9) ++ [ "0" ];
in
{
  flake-file.inputs.nixos-hardware.url = "github:nixos/nixos-hardware";

  den.hosts.x86_64-linux.vulkan = {
    system-access-groups = [ "admins" ];
    settings.disk.btrfs = {
      device = "/dev/disk/by-id/nvme-WD_BLACK_SN8100_2000GB_25264U800487";
      partitionName = "NIXOS";
      subvolumePrefix = "@/";
    };
  };

  # crs320's ether1: Trusted native, Management tagged. Statically addressed
  # by den.aspects.base.network, which also matches the NIC by MAC.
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
      disk.btrfs
      impermanence
      system.logs
      base.network
      dev.libvirt
      dev.docker
      hardware.razer
      hardware.openrgb
      games.helldivers2
      shell.atuin.sync
    ];

    nixos =
      { config, ... }:
      {
        imports = [
          # Decrypts with secrets/hosts/vulkan/age-key (impermanence sets keyFile).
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

        # Incus' UI (dev.incus listens on [::]:8443).
        networking.firewall.allowedTCPPorts = [ 8443 ];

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

        boot = {
          kernelParams = lib.mkAfter (
            [ "boot.shell_on_fail" ]
            # HDMI 2.1 FRL ships disabled before 7.4 (DC_FRL_MASK, 0x400); 7.4 defaults to 0x402.
            ++ lib.optional (lib.versionOlder (lib.versions.majorMinor config.boot.kernelPackages.kernel.version) "7.4") "amdgpu.dcfeaturemask=0x402"
          );

          binfmt.emulatedSystems = [ "aarch64-linux" ];

          loader.systemd-boot.windows."11".efiDeviceHandle = "HD0b";
        };
      };

    homeManager = {
      # programs.umbriel.settings.layout.mode = "master";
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

  # Pushed over SSH from another host; `colmena apply-local --sudo` on vulkan itself.
  fleet.colmena.deployment.vulkan = {
    targetHost = config.den.devices.vulkan.address;
    allowLocalDeployment = true;
  };
}
