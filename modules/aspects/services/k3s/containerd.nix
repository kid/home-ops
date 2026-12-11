# System containerd for k3s, so image layers use the zfs snapshotter.
{ den, ... }:
{
  den.aspects.services.k3s.containerd = {
    # /var/lib/containerd is its own dataset: a bind-mount would shadow it.
    persist.directories = [ "/var/lib/cni" ];

    datasets."zroot/local/containerd" = {
      mountpoint = "/var/lib/containerd";
      properties = {
        mountpoint = "legacy";
        atime = "off";
        recordsize = "128K";
      };
    };

    # The zfs snapshotter needs its root to be a dataset mountpoint.
    datasets."zroot/local/containerd/snapshotter" = {
      mountpoint = "/var/lib/containerd/io.containerd.snapshotter.v1.zfs";
      properties = {
        mountpoint = "legacy";
        atime = "off";
        recordsize = "128K";
      };
    };

    nixos =
      {
        config,
        lib,
        host,
        ...
      }:
      let
        hasCilium = host.hasAspect den.aspects.services.k3s.cilium;
        hasZfs = config.boot.zfs.enabled;
      in
      {
        systemd.services.k3s.requires = [ "containerd.service" ];

        virtualisation.containerd = {
          enable = true;
          settings.plugins = {
            "io.containerd.grpc.v1.cri".cni.bin_dir =
              if hasCilium then "/opt/cni/bin" else "/var/lib/rancher/k3s/data/cni";
            "io.containerd.grpc.v1.cri".cni.conf_dir = lib.mkIf (
              !hasCilium
            ) "/var/lib/rancher/k3s/agent/etc/cni/net.d";
            "io.containerd.transfer.v1.local".unpack_config = lib.mkIf hasZfs [
              {
                platform = "linux/amd64";
                snapshotter = "zfs";
              }
            ];
            # The runc runtime has its own snapshotter, defaulting to overlayfs.
            "io.containerd.grpc.v1.cri".containerd.runtimes.runc = lib.mkIf hasZfs {
              runtime_type = "io.containerd.runc.v2";
              snapshotter = "zfs";
            };
          };
        };
      }
      # The snapshotter's datasets, which disko-zfs would otherwise destroy.
      // lib.optionalAttrs (host.hasAspect den.aspects.system.disk.zfs) {
        disko.zfs.settings.ignoredDatasets = [ "zroot/local/containerd/snapshotter/*" ];
      };
  };
}
