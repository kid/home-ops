# The VictoriaMetrics operator and its CRDs, a Flux application of its own:
# victoria-metrics (victoria-metrics/) holds the CRs it reconciles.
_: {
  den.aspects.kubernetes.monitoring.victoria-metrics-operator.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      pkgs,
      ...
    }:
    let
      sources = pkgs.callPackage ./_upstream-sources.nix { };
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "victoria-metrics";
          chart = charts.victoriametrics.victoria-metrics-operator;
          kindFilter = [
            "VMSingle"
            "VLSingle"
            "VMAgent"
            "VMAlert"
            "VMAlertmanager"
            "VMAuth"
            "VMNodeScrape"
            "VMStaticScrape"
            "VMServiceScrape"
            "VMPodScrape"
            "VMRule"
            "VMProbe"
          ];
        })
      ];

      applications.victoria-metrics-operator = {
        namespace = "monitoring";
        flux.dependsOn = [ "cert-manager" ];

        resources.ciliumNetworkPolicies.victoria-metrics-operator =
          with cluster.methods.netpol;
          mkPolicy { "app.kubernetes.io/name" = "victoria-metrics-operator"; } {
            ingress = [ (webhookIngress 9443) ];
            egress = [ apiserverEgress ];
          };

        # The k8s-stack's release name, kept: it's in every selector.
        helm.releases.victoria-metrics-operator = {
          name = "victoria-metrics";
          chart = charts.victoriametrics.victoria-metrics-operator;
          values = {
            crds.plain = true;
            # The default version of every component the operator runs: the
            # rules' and dashboards' releases (_upstream-sources.nix).
            env = [
              {
                name = "VM_METRICS_VERSION";
                value = sources.victoriaMetrics.rev;
              }
              {
                name = "VM_LOGS_VERSION";
                value = sources.victoriaLogs.rev;
              }
              {
                name = "VM_VMALERTMANAGER_ALERTMANAGERVERSION";
                # renovate: datasource=docker depName=prom/alertmanager
                value = "v0.35.0";
              }
            ];
            serviceMonitor.enabled = true;
            admissionWebhooks = {
              policy = "Ignore";
              certManager.enabled = true;
            };
            # Single replica: overrides the chart's --leader-elect; Recreate keeps an update from running two.
            extraArgs.leader-elect = "false";
            strategy = {
              type = "Recreate";
              rollingUpdate = null;
            };
            resources = {
              requests = {
                cpu = "10m";
                memory = "128Mi";
              };
              limits.memory = "256Mi";
            };
          };
        };
      };
    };
}
