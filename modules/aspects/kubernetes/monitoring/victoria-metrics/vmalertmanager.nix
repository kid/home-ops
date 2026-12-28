# VMAlertmanager.
_: {
  den.aspects.kubernetes.monitoring.victoria-metrics.k8s-manifests =
    { cluster, ... }:
    {
      applications.victoria-metrics = {
        resources.ciliumNetworkPolicies.vmalertmanager =
          with cluster.methods.netpol;
          mkPolicy { "app.kubernetes.io/name" = "vmalertmanager"; } { egress = [ apiserverEgress ]; };

        # Its config is home-assistant/alertmanager.nix's, else the operator's blackhole default.
        resources.vmAlertmanagers.victoria-metrics.spec = {
          logFormat = "json";
          configReloaderExtraArgs.loggerFormat = "json";
          routePrefix = "/";
          selectAllByDefault = true;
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
}
