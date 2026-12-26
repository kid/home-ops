# Log anomaly alerts: a second VMAlert turns VictoriaLogs into per-container
# line and error counts (LogsQL recording rules, vmalert has one datasource),
# and the main VMAlert alerts on those series against their own baseline.
_:
let
  # Selects the rules for the logs VMAlert; the main one excludes them.
  ruleLabel = "vmalert";
  ruleLabelValue = "logs";

  # host is set only on the hosts' journal logs; empty labels are dropped on write.
  byStream = "rename k8s.namespace.name as namespace, k8s.container.name as container, host.name as host | stats by (namespace, container, host)";

  stream = "{{ if $labels.host }}{{ $labels.host }}{{ else }}{{ $labels.namespace }}/{{ $labels.container }}{{ end }}";

  # The last 10 minutes' mean against the last day's; a series with no variance (stddev 0) gives +Inf.
  zScore =
    metric:
    "(avg_over_time(${metric}[10m]) - avg_over_time(${metric}[1d])) / stddev_over_time(${metric}[1d])";
in
{
  den.aspects.kubernetes.victoria-metrics.logs.k8s-manifests =
    { cluster, ... }:
    {
      # Untyped, like the hosts' VMAuth: VMAlert isn't in the chart's CRD module.
      applications.victoria-metrics.yamls = [
        (builtins.toJSON {
          apiVersion = "operator.victoriametrics.com/v1beta1";
          kind = "VMAlert";
          metadata = {
            name = "logs";
            namespace = "monitoring";
          };
          spec = {
            logFormat = "json";
            configReloaderExtraArgs.loggerFormat = "json";
            # Like the main VMAlert's; the logs panel shows the rule's lines, without its stats.
            extraArgs = {
              "external.url" = "https://${cluster.methods.mkAppHostname "grafana"}";
              "external.alert.source" =
                import ./_alert-link.nix ''var-logsql={{ .Expr|reReplaceAll `(?s)\s*\|\s*stats\s.*` ""|queryEscape }}'';
            };
            datasource.url = "http://vlsingle-victoria-metrics.monitoring.svc:9428";
            remoteWrite.url = "http://vmsingle-victoria-metrics.monitoring.svc:8428";
            remoteRead.url = "http://vmsingle-victoria-metrics.monitoring.svc:8428";
            notifiers = [
              {
                url = "http://vmalertmanager-victoria-metrics-0.vmalertmanager-victoria-metrics.monitoring.svc:9093";
              }
            ];
            evaluationInterval = "1m";
            ruleSelector.matchLabels.${ruleLabel} = ruleLabelValue;
            resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "128Mi";
            };
          };
        })
        # Grafana's rule discovery fails on anything but 200 or 404 for
        # buildinfo, and vmalert answers 400; VMSingle's (no features) reads as
        # plain Prometheus.
        (builtins.toJSON {
          apiVersion = "operator.victoriametrics.com/v1beta1";
          kind = "VMAuth";
          metadata = {
            name = "vmalert-logs";
            namespace = "monitoring";
          };
          spec = {
            logFormat = "json";
            configReloaderExtraArgs.loggerFormat = "json";
            unauthorizedUserAccessSpec.targetRefs = [
              {
                crd = {
                  kind = "VMSingle";
                  name = "victoria-metrics";
                  namespace = "monitoring";
                };
                paths = [ "/api/v1/status/buildinfo" ];
              }
              {
                crd = {
                  kind = "VMAlert";
                  name = "logs";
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
        })
      ];

      # Its rules and alerts for Grafana's alert list (the alert dashboard); vmalert serves no queries.
      applications.victoria-metrics.resources.grafanaDatasources.vmalert-logs.spec = {
        uid = "vmalert-logs";
        instanceSelector.matchLabels.dashboards = "grafana";
        datasource = {
          name = "VictoriaLogs alerts";
          type = "prometheus";
          access = "proxy";
          url = "http://vmauth-vmalert-logs.monitoring.svc:8427";
        };
      };

      applications.victoria-metrics.resources.vmRules = {
        logs-recording = {
          metadata.labels.${ruleLabel} = ruleLabelValue;
          # vmalert appends `_time:<interval>`, delayed by -rule.evalDelay (30s) for ingestion.
          spec.groups = [
            {
              name = "logs-recording";
              type = "vlogs";
              interval = "1m";
              rules = [
                {
                  record = "logs:lines:1m";
                  expr = "* | ${byStream} count() as lines";
                }
                {
                  record = "logs:errors:1m";
                  expr = "* | ${byStream} count() if (severity_text:in(ERROR,FATAL)) as errors";
                }
              ];
            }
          ];
        };

        logs-anomalies.spec.groups = [
          {
            name = "logs-anomalies";
            # 5m: a burst rarely outlasts the 10m window; longer never fired over a week of logs.
            rules = [
              {
                alert = "LogErrorSpike";
                expr = "${zScore "logs:errors:1m"} > 3 and sum_over_time(logs:errors:1m[10m]) > 20";
                for = "5m";
                labels.severity = "warning";
                annotations.summary = "${stream} logs errors {{ $value | humanize }} standard deviations above its last day";
              }
              {
                alert = "LogVolumeSpike";
                expr = "${zScore "logs:lines:1m"} > 4 and sum_over_time(logs:lines:1m[10m]) > 1000";
                for = "5m";
                labels.severity = "warning";
                annotations.summary = "${stream} logs {{ $value | humanize }} standard deviations more lines than over its last day";
              }
              {
                # Continuous loggers only: logged in at least 300 of the 360 minutes before.
                # Silent while no stream records at all: RecordingRulesNoData covers that.
                alert = "LogStreamStopped";
                expr = ''(count_over_time(logs:lines:1m{namespace!=""}[6h] offset 30m) > 300 unless count_over_time(logs:lines:1m[30m])) and on () count(count_over_time(logs:lines:1m[30m])) > 0'';
                for = "5m";
                labels.severity = "warning";
                annotations.summary = "${stream} has logged nothing for 30 minutes";
              }
            ];
          }
        ];
      };
    };
}
