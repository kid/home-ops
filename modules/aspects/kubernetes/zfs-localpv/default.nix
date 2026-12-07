# OpenEBS LocalPV-ZFS: node-local volumes as ZFS datasets under a parent
# dataset each node creates (den.aspects.k3s.zfs-localpv-node,
# modules/aspects/services/k3s/zfs-localpv.nix), with ZFS snapshots behind
# VolumeSnapshots. The standalone chart, not the openebs umbrella one.
#
# The node plugin runs `zfs` through the chart's openebs-zfspv-bin wrapper:
# `chroot /host <zfs.bin>` after trying /sbin/zfs and /usr/sbin/zfs, neither
# of which exists on NixOS. zfs.bin is the node's own wrapper around the
# system's zfs, the userland built for its ZFS kernel module, which lists
# only zroot as a pool (modules/aspects/services/k3s/zfs-localpv.nix).
_:
let
  # The parent dataset den.aspects.k3s.zfs-localpv-node creates on every node.
  poolname = "zroot/k8s";
in
{
  den.aspects.kubernetes.zfs-localpv.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      ...
    }:
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "snapshot-controller";
          chart = charts.home-operations.snapshot-controller;
          kindFilter = [ "VolumeSnapshotClass" ];
        })
      ];

      # The node plugin is privileged, on the host network and its root.
      podSecurity.namespaces.zfs-localpv = "privileged";

      applications.zfs-localpv = {
        namespace = "zfs-localpv";

        # The node plugin runs hostNetwork: true, outside pod policies.
        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          zfs-localpv-controller = mkPolicy { name = "openebs-zfs-controller"; } {
            egress = [ apiserverEgress ];
          };
        };

        helm.releases.zfs-localpv = {
          chart = charts.openebs.zfs-localpv;
          values = {
            zfs.bin = "/etc/zfs-localpv/zfs";
            analytics.enabled = false;
            # den.aspects.kubernetes.snapshot-controller installs the
            # VolumeSnapshot CRDs and the one snapshot-controller.
            crds.csi.volumeSnapshots.enabled = false;
            zfsController.snapshotController.enabled = false;
          };
        };

        resources.storageClasses.zfs = {
          metadata.annotations."storageclass.kubernetes.io/is-default-class" = "true";
          provisioner = "zfs.csi.openebs.io";
          volumeBindingMode = "WaitForFirstConsumer";
          allowVolumeExpansion = true;
          reclaimPolicy = "Delete";
          parameters = {
            inherit poolname;
            fstype = "zfs";
          };
        };

        resources.volumeSnapshotClasses.zfs = {
          metadata.annotations."snapshot.storage.kubernetes.io/is-default-class" = "true";
          driver = "zfs.csi.openebs.io";
          deletionPolicy = "Delete";
        };
      };
    };
}
