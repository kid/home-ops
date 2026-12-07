# Node side of zfs-localpv (modules/aspects/kubernetes/zfs-localpv/default.nix): the
# parent dataset its StorageClass's `poolname` names. Only on a
# den.aspects.disk.zfs host, which applies the `datasets` quirk.
#
# Outside zroot/local/root, so the volumes survive the rollback on boot.
# canmount=off: the driver creates each volume as a child dataset with
# mountpoint=legacy and mounts it itself.
_: {
  den.aspects.k3s.zfs-localpv-node = {
    datasets."zroot/k8s".properties = {
      canmount = "off";
      mountpoint = "none";
    };

    nixos =
      { config, pkgs, ... }:
      {
        # The volumes, and the clones restored from their snapshots, are the
        # driver's: disko-zfs would list each one as a dataset to destroy.
        disko.zfs.settings.ignoredDatasets = [ "zroot/k8s/*" ];

        # The node plugin's zfs.bin, which it runs under `chroot /host`. Each
        # minute it lists every pool's top-level datasets for the ZFSNode's
        # capacity: on a node with a data pool of spun-down disks, that reads
        # the pool's metadata and wakes them whenever the ARC has dropped it.
        # Only zroot holds volumes.
        environment.etc."zfs-localpv/zfs".source = pkgs.writeShellScript "zfs-localpv-zfs" ''
          if [ "$*" = "list -d 1 -s name -o name,guid,available,used -H -p" ]; then
            exec ${config.boot.zfs.package}/bin/zfs "$@" zroot
          fi
          exec ${config.boot.zfs.package}/bin/zfs "$@"
        '';
      };
  };
}
