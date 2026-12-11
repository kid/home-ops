# Node side of zfs-localpv: the parent dataset its StorageClass names.
_: {
  den.aspects.services.k3s.zfs-localpv = {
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

        # The node plugin's zfs.bin: only zroot holds volumes, so don't wake
        # spun-down data pools listing them.
        environment.etc."zfs-localpv/zfs".source = pkgs.writeShellScript "zfs-localpv-zfs" ''
          if [ "$*" = "list -d 1 -s name -o name,guid,available,used -H -p" ]; then
            exec ${config.boot.zfs.package}/bin/zfs "$@" zroot
          fi
          exec ${config.boot.zfs.package}/bin/zfs "$@"
        '';
      };
  };
}
