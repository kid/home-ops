# The ServiceMonitor/PodMonitor CRDs: victoria-metrics-operator converts these
# objects, and charts' serviceMonitor toggles fail to apply without them.
_: {
  den.aspects.kubernetes.monitoring.prometheus-operator-crds.k8s-manifests =
    { charts, ... }:
    {
      applications.prometheus-operator-crds = {
        namespace = "monitoring";

        helm.releases.prometheus-operator-crds.chart = charts.prometheus-community.prometheus-operator-crds;
      };
    };
}
