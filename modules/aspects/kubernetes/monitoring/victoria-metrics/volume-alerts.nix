# An early, fixed-threshold warning for small volumes, which the upstream KubePersistentVolumeFillingUp rules catch late.
_: {
  den.aspects.kubernetes.monitoring.victoria-metrics.k8s-manifests = _: {
    applications.victoria-metrics.resources.vmRules.persistent-volumes.spec.groups = [
      {
        name = "persistent-volumes";
        rules = [
          {
            alert = "PersistentVolumeUsageHigh";
            expr = ''
              (
                kubelet_volume_stats_used_bytes{job="kubelet", metrics_path="/metrics"}
                  /
                kubelet_volume_stats_capacity_bytes{job="kubelet", metrics_path="/metrics"}
              ) > 0.8
              unless on(cluster, namespace, persistentvolumeclaim)
              kube_persistentvolumeclaim_access_mode{access_mode="ReadOnlyMany"} == 1
              unless on(cluster, namespace, persistentvolumeclaim)
              kube_persistentvolumeclaim_labels{label_excluded_from_alerts="true"} == 1
            '';
            for = "5m";
            labels.severity = "warning";
            annotations.summary = "{{ $labels.namespace }}/{{ $labels.persistentvolumeclaim }} is {{ $value | humanizePercentage }} full";
          }
        ];
      }
    ];
  };
}
