# Grafana's datasources for VictoriaMetrics, VictoriaLogs and Alertmanager.
{ den, ... }:
{
  den.aspects.kubernetes.monitoring.grafana-operator.k8s-manifests =
    { cluster, lib, ... }:
    let
      podMetricsLink = {
        name = "Pod metrics";
        matcherType = "label";
        matcherRegex = "k8s.pod.name";
        urlDisplayLabel = "Pod CPU and memory";
        url =
          "/explore?schemaVersion=1&orgId=1&panes="
          + (
            {
              pod = {
                datasource = "VictoriaMetrics";
                range = {
                  from = "now-1h";
                  to = "now";
                };
                queries = [
                  {
                    refId = "cpu";
                    datasource = {
                      type = "prometheus";
                      uid = "VictoriaMetrics";
                    };
                    expr = ''sum by (container) (rate(container_cpu_usage_seconds_total{pod="__POD__",container!=""}[5m]))'';
                  }
                  {
                    refId = "memory";
                    datasource = {
                      type = "prometheus";
                      uid = "VictoriaMetrics";
                    };
                    expr = ''sum by (container) (container_memory_working_set_bytes{pod="__POD__",container!=""})'';
                  }
                ];
              };
            }
            |> builtins.toJSON
            |> lib.escapeURL
            |> builtins.replaceStrings [ "__POD__" ] [ "\${__value.raw}" ]
          );
      };
      includes =
        aspect: lib.attrByPath aspect null den.aspects.kubernetes.monitoring |> cluster.includesAspect;
    in
    lib.mkMerge [
      (lib.mkIf (includes [ "victoria-logs" ]) {
        applications.grafana-operator.resources.grafanaDatasources.vm-logs.spec = {
          uid = "vm-logs";
          instanceSelector.matchLabels.dashboards = "grafana";
          datasource = {
            name = "VictoriaLogs";
            type = "victoriametrics-logs-datasource";
            access = "proxy";
            url = "http://vlsingle-victoria-metrics.monitoring.svc:9428";
            jsonData = {
              otelPreset = {
                enabled = true;
                detection.severity = {
                  field = "severity_text";
                  valueCase = "string";
                  source = "manual";
                };
              };
              derivedFields = [ podMetricsLink ];
            };
          };
        };
      })

      # The logs VMAlert's rules and alerts for Grafana's alert list (the alert
      # dashboard); vmalert serves no queries.
      (lib.mkIf
        (includes [
          "victoria-logs"
          "alerting"
        ])
        {
          applications.grafana-operator.resources.grafanaDatasources.vmalert-logs.spec = {
            uid = "vmalert-logs";
            instanceSelector.matchLabels.dashboards = "grafana";
            datasource = {
              name = "VictoriaLogs alerts";
              type = "prometheus";
              access = "proxy";
              # The internal VMAuth routes this prefix (../victoria-metrics/vmalert.nix):
              # Grafana's rule discovery fails on anything but 200 or 404 for buildinfo,
              # and vmalert answers 400.
              url = "http://vmauth-victoria-metrics-internal.monitoring.svc:8427/vmalert-logs";
            };
          };
        }
      )

      (lib.mkIf (includes [ "victoria-metrics" ]) {
        applications.grafana-operator = {
          # Fixed uids, so links into them survive a datasource's recreation.
          resources.grafanaDatasources.vm-metrics.spec = {
            uid = "vm-metrics";
            instanceSelector.matchLabels.dashboards = "grafana";
            datasource = {
              name = "VictoriaMetrics";
              type = "victoriametrics-metrics-datasource";
              access = "proxy";
              url = "http://vmsingle-victoria-metrics.monitoring.svc:8428";
              isDefault = true;
            };
          };

          resources.grafanaDatasources.victoria-metrics-prometheus.spec = {
            instanceSelector.matchLabels.dashboards = "grafana";
            datasource = {
              name = "Prometheus";
              uid = "VictoriaMetrics";
              type = "prometheus";
              access = "proxy";
              url = "http://vmsingle-victoria-metrics.monitoring.svc:8428/prometheus";
              isDefault = false;
              jsonData.timeInterval = "30s";
            };
          };

          # Alerts and silences in Grafana's alerting UI; routing stays in Nix, read-only there.
          resources.grafanaDatasources.vm-alertmanager.spec = {
            uid = "vm-alertmanager";
            instanceSelector.matchLabels.dashboards = "grafana";
            datasource = {
              name = "Alertmanager";
              type = "alertmanager";
              access = "proxy";
              url = "http://vmalertmanager-victoria-metrics.monitoring.svc:9093";
              jsonData = {
                implementation = "prometheus";
                # Grafana-managed rules keep Grafana's own Alertmanager.
                handleGrafanaManagedAlerts = false;
              };
            };
          };
        };
      })
    ];
}
