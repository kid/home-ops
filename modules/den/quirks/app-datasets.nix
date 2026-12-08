# ZFS datasets k3s-prd-0 creates on zroot (not tank, whose disks spin down)
# for cluster-scoped Kubernetes app aspects.
{ config, ... }:
let
  appDataset = cluster: app: {
    dataset = "zroot/clusters/${cluster}/apps/${app}";
    path = "/srv/clusters/${cluster}/apps/${app}";
  };
  nfsServer = config.den.devices.k3s-prd-0.address;
in
{
  den.quirks.app-datasets.description = "zroot datasets k3s-prd-0 creates for cluster-scoped Kubernetes app aspects, optionally exported over NFS";

  den.clusterMethods.appDataset = cluster: appDataset cluster.name;
  den.clusterMethods.nfsServer = _: nfsServer;
}
