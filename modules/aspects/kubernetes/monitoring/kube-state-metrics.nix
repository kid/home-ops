# kube-state-metrics: the cluster's objects as metrics, job kube-state-metrics
# for the upstream rules and dashboards.
_: {
  den.aspects.kubernetes.monitoring.kube-state-metrics.k8s-manifests =
    { charts, cluster, ... }:
    let
      # The k8s-stack's release name, kept: it's in the immutable selectors.
      release = "victoria-metrics";
    in
    {
      applications.kube-state-metrics = {
        namespace = "monitoring";
        flux.dependsOn = [ "victoria-metrics-operator" ];

        resources.ciliumNetworkPolicies.kube-state-metrics =
          with cluster.methods.netpol;
          mkPolicy { "app.kubernetes.io/name" = "kube-state-metrics"; } {
            egress = [ apiserverEgress ];
          };

        helm.releases.kube-state-metrics = {
          name = release;
          chart = charts.prometheus-community.kube-state-metrics;
          values.resources = {
            requests = {
              cpu = "10m";
              memory = "64Mi";
            };
            limits.memory = "128Mi";
          };
        };

        resources.vmServiceScrapes."${release}-kube-state-metrics".spec = {
          jobLabel = "app.kubernetes.io/name";
          selector.matchLabels = {
            "app.kubernetes.io/instance" = release;
            "app.kubernetes.io/name" = "kube-state-metrics";
          };
          endpoints = [
            {
              port = "http";
              honorLabels = true;
              metricRelabelConfigs = [
                {
                  action = "labeldrop";
                  regex = "(uid|container_id|image_id)";
                }
              ];
            }
          ];
        };
      };
    };
}
