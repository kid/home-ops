# Empties the btrfs root subvolume on every boot.
{ den, ... }:
{
  den.aspects.system.impermanence.rollback-btrfs.nixos =
    { host, lib, ... }:
    let
      cfg = host.settings.system.disk.btrfs;
      root = lib.removePrefix "/" "${cfg.subvolumePrefix}root";
    in
    {
      config =
        lib.mkIf
          (host.hasAspect den.aspects.system.disk.btrfs && host.settings.system.impermanence.wipeRootOnBoot)
          {
            # Root gets nested subvolumes a plain delete refuses with ENOTEMPTY.
            boot.initrd.systemd.services.rollback-root = {
              description = "Recreate the root subvolume empty";
              wantedBy = [ "initrd.target" ];
              after = [ "initrd-root-device.target" ];
              before = [ "sysroot.mount" ];
              unitConfig.DefaultDependencies = "no";
              serviceConfig.Type = "oneshot";
              script = ''
                mkdir -p /mnt
                mount -t btrfs -o subvolid=5 /dev/disk/by-partlabel/disk-main-${cfg.partitionName} /mnt
                btrfs subvolume delete --recursive /mnt/${root}
                btrfs subvolume create /mnt/${root}
                umount /mnt
              '';
            };
          };
    };
}
