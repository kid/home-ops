# OpenEBS LocalPV-ZFS: node-local volumes as ZFS datasets, with snapshots.
# Its `zfs` wrapper chroots into the host's zfs.bin, as NixOS has no /sbin/zfs.
_:
let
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
            # The default "All" makes every node label a CSI topology key, deprecated
            # beta.kubernetes.io/* ones included. PVs only pin openebs.io/nodeid, which
            # the driver always adds (with openebs.io/nodename).
            zfsNode.allowedTopologyKeys = "kubernetes.io/hostname";
            analytics.enabled = false;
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
