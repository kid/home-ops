# VictoriaMetrics' metrics, logs and alerting: CRs the operator
# (../victoria-metrics-operator.nix) reconciles, a file per component.
_: {
  den.aspects.kubernetes.monitoring.victoria-metrics.k8s-manifests = _: {
    applications.victoria-metrics = {
      namespace = "monitoring";
      flux.dependsOn = [ "victoria-metrics-operator" ];

      # The namespace's components reach each other.
      resources.ciliumNetworkPolicies.monitoring-internal.spec = {
        endpointSelector = { };
        ingress = [ { fromEndpoints = [ { } ]; } ];
        egress = [ { toEndpoints = [ { } ]; } ];
      };
    };
  };
}
