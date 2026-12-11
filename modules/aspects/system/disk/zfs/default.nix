# Single-disk ZFS layout: an ESP and the zroot pool, with the @empty snapshot
# den.aspects.system.impermanence rolls back to.
{
  den,
  inputs,
  lib,
  ...
}:
let
  emptySnapshot =
    name: "zfs list -t snapshot -H -o name | grep -E '^${name}@empty$' || zfs snapshot ${name}@empty";
in
{
  flake-file.inputs.disko = {
    # nix-community/disko#1277 (unmerged): fixes vmWithDisko against nixpkgs' vmTools.
    url = "github:AlexLov/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # Applies the `datasets` quirk on every activation, without a reformat.
  flake-file.inputs.disko-zfs = {
    url = "github:numtide/disko-zfs";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.flake-parts.follows = "flake-parts";
    inputs.disko.follows = "disko";
  };

  den.aspects.system.disk.zfs = {
    includes = [ den.aspects.system.disk.zfs.collect ];

    settings.device = lib.mkOption {
      type = lib.types.str;
      description = "Stable disk identifier disko partitions (e.g. /dev/disk/by-id/nvme-...)";
    };

    nixos =
      { host, lib, ... }:
      {
        imports = [
          inputs.disko.nixosModules.disko
          inputs.disko-zfs.nixosModules.default
        ];
        disko.zfs.enable = true;

        boot.supportedFilesystems = [ "zfs" ];
        # mkDefault: vmWithDisko imports by uuid, as /dev/disk/by-id is empty in VMs.
        boot.zfs = {
          devNodes = lib.mkDefault "/dev/disk/by-id";
          forceImportRoot = lib.mkDefault false;
          forceImportAll = lib.mkDefault false;
        };
        services.zfs = {
          autoScrub.enable = true;
          trim.enable = true;
        };

        disko.devices = {
          disk.disk0 = {
            type = "disk";
            inherit (host.settings.system.disk.zfs) device;
            content = {
              type = "gpt";
              partitions = {
                ESP = {
                  size = "500M";
                  type = "EF00";
                  content = {
                    type = "filesystem";
                    format = "vfat";
                    mountpoint = "/boot";
                  };
                };
                root = {
                  size = "100%";
                  content = {
                    type = "zfs";
                    pool = "zroot";
                  };
                };
              };
            };
          };

          zpool.zroot = {
            type = "zpool";
            options = {
              ashift = "12";
              autotrim = "on";
            };
            rootFsOptions = {
              acltype = "posixacl";
              canmount = "off";
              checksum = "edonr";
              compression = "zstd";
              xattr = "sa";
              "com.sun:auto-snapshot" = "false";
            };
            postCreateHook = emptySnapshot "zroot";

            datasets = {
              reserved = {
                type = "zfs_fs";
                options = {
                  mountpoint = "none";
                  reservation = "256M";
                };
              };

              # Taken before anything writes to the root.
              "local/root" = {
                type = "zfs_fs";
                mountpoint = "/";
                options.mountpoint = "legacy";
                postCreateHook = emptySnapshot "zroot/local/root";
              };

              "local/nix" = {
                type = "zfs_fs";
                mountpoint = "/nix";
                options.mountpoint = "legacy";
              };

              "local/home" = {
                type = "zfs_fs";
                mountpoint = "/home";
                options.mountpoint = "legacy";
              };

              "local/persist" = {
                type = "zfs_fs";
                mountpoint = "/persist";
                options.mountpoint = "legacy";
              };

              "local/cache" = {
                type = "zfs_fs";
                mountpoint = "/cache";
                options.mountpoint = "legacy";
              };

            };
          };
        };

        fileSystems."/".neededForBoot = true;
        fileSystems."/nix".neededForBoot = true;
        fileSystems."/home".neededForBoot = true;
        fileSystems."/persist".neededForBoot = true;
        fileSystems."/cache".neededForBoot = true;

        # vmWithDisko rebuilds fileSystems: re-state impermanence's neededForBoot.
        virtualisation.vmVariantWithDisko.virtualisation.fileSystems = {
          "/persist".neededForBoot = true;
          "/cache".neededForBoot = true;
        };
      };
  };
}
