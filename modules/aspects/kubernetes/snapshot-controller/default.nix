# The VolumeSnapshot CRDs and snapshot-controller, which k3s doesn't ship.
_: {
  den.aspects.kubernetes.snapshot-controller.k8s-manifests =
    { charts, cluster, ... }:
    {
      applications.snapshot-controller = {
        namespace = "snapshot-controller";

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          snapshot-controller = mkPolicy { "app.kubernetes.io/name" = "snapshot-controller"; } {
            ingress = [ (scrapeIngress [ 8080 ]) ];
            egress = [ apiserverEgress ];
          };
        };

        helm.releases.snapshot-controller = {
          chart = charts.home-operations.snapshot-controller;
          values = {
            monitoring.serviceMonitor.enabled = true;
            # Single replica; /healthz/leader-election only exists with leader election on.
            controller.leaderElection.enabled = false;
            controller.extraArgs = [ "--logging-format=json" ];
            livenessProbe.httpGet.path = "/metrics";
            readinessProbe.httpGet.path = "/metrics";
            resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "128Mi";
            };
          };
        };
      };
    };
}
