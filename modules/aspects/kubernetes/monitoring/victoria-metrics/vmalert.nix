# VMAlert on the upstream rules (../_upstream-rules.nix) and every app's VMRules, through
# the internal VMAuth, at vmalert.<domain>.
_: {
  den.aspects.kubernetes.monitoring.victoria-metrics.k8s-manifests =
    {
      cluster,
      lib,
      pkgs,
      ...
    }:
    let
      alertSource = import ../_alert-link.nix "var-promql={{ .Expr|queryEscape }}";
      sources = pkgs.callPackage ../_upstream-sources.nix { };
      vmsingleUrl = "http://vmsingle-victoria-metrics.monitoring.svc.cluster.local.:8428";
    in
    {
      applications.victoria-metrics = {
        imports = [
          (import ../_operator-route.nix {
            inherit cluster;
            name = "vmalert";
            host = "vmalert";
            port = 8080;
          })
          (import ../_upstream-rules.nix { inherit lib sources; }).victoria-metrics
        ];

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          vmalert = mkPolicy { "app.kubernetes.io/name" = "vmalert"; } {
            ingress = [ (gatewayIngress 8080) ];
          };
          vmauth = mkPolicy { "app.kubernetes.io/name" = "vmauth"; } { egress = [ apiserverEgress ]; };
        };

        resources.vmAlerts.victoria-metrics.spec = {
          logFormat = "json";
          configReloaderExtraArgs.loggerFormat = "json";
          extraArgs = {
            "external.alert.source" = alertSource;
            "external.url" = "https://${cluster.methods.mkAppHostname "grafana"}";
            "http.pathPrefix" = "/";
            "remoteWrite.disablePathAppend" = "true";
          };
          evaluationInterval = "20s";
          # The internal VMAuth: metrics from VMSingle, LogsQL from VLSingle.
          datasource.url = "http://vmauth-victoria-metrics-internal.monitoring.svc.cluster.local.:8427";
          remoteRead.url = vmsingleUrl;
          remoteWrite.url = "${vmsingleUrl}/api/v1/write";
          notifiers = [
            {
              url = "http://vmalertmanager-victoria-metrics-0.vmalertmanager-victoria-metrics.monitoring.svc.cluster.local.:9093";
            }
          ];
          selectAllByDefault = true;
          # LogsQL rules (../victoria-logs/alerting.nix) run on their own VMAlert. A nil
          # namespace selector would limit discovery to `monitoring`.
          ruleSelector.matchExpressions = [
            {
              key = "vmalert";
              operator = "DoesNotExist";
            }
          ];
          ruleNamespaceSelector = { };
          resources = {
            requests = {
              cpu = "10m";
              memory = "64Mi";
            };
            limits.memory = "128Mi";
          };
        };

        # VMSingle's buildinfo (no features) under the logs VMAlert's prefix
        # (../victoria-logs/alerting.nix) reads as plain Prometheus to Grafana's rule UI, then the
        # logs VMAlert, LogsQL queries and everything else.
        resources.vmAuths.victoria-metrics-internal.spec = {
          logFormat = "json";
          configReloaderExtraArgs.loggerFormat = "json";
          unauthorizedUserAccessSpec.targetRefs = [
            {
              crd = {
                kind = "VMSingle";
                name = "victoria-metrics";
                namespace = "monitoring";
              };
              paths = [ "/vmalert-logs/api/v1/status/buildinfo" ];
              drop_src_path_prefix_parts = 1;
            }
            {
              crd = {
                kind = "VMAlert";
                name = "logs";
                namespace = "monitoring";
              };
              paths = [ "/vmalert-logs/.*" ];
              drop_src_path_prefix_parts = 1;
            }
            {
              crd = {
                kind = "VLSingle";
                name = "victoria-metrics";
                namespace = "monitoring";
              };
              paths = [ "/select/logsql/.*" ];
            }
            {
              crd = {
                kind = "VMSingle";
                name = "victoria-metrics";
                namespace = "monitoring";
              };
              paths = [ "/.*" ];
            }
          ];
          resources = {
            requests = {
              cpu = "10m";
              memory = "32Mi";
            };
            limits.memory = "64Mi";
          };
        };
      };
    };
}
