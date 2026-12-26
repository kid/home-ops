# Falco: runtime intrusion detection on every node, from the kernel's syscalls (modern
# eBPF probe) against the stock rules. It only detects; its JSON alerts go through the
# OTel collector to VictoriaLogs, and the logs VMAlert raises them.
{ den, ... }:
let
  namespace = "falco";
  release = "falco";
  webPort = 8765;
  podLabels = {
    "app.kubernetes.io/name" = "falco";
    "app.kubernetes.io/instance" = release;
  };
  # The nodes' system containerd (services.k3s.containerd), for the container and pod names on each alert.
  containerdSocket = "/run/containerd/containerd.sock";
  # Released apart from the chart, which installs whatever `falco-rules:5` points to.
  rulesRef = "ghcr.io/falcosecurity/rules/falco-rules";
  # renovate: datasource=docker depName=ghcr.io/falcosecurity/rules/falco-rules
  rulesVersion = "5.2.0";
in
{
  den.aspects.kubernetes.falco.k8s-manifests =
    {
      charts,
      cluster,
      lib,
      ...
    }:
    {
      # Host /proc, /etc, /dev and the containerd socket are hostPath mounts.
      podSecurity.namespaces.${namespace} = "privileged";

      applications.victoria-metrics.resources.vmRules.falco =
        lib.mkIf (cluster.includesAspect den.aspects.kubernetes.monitoring.victoria-metrics.logs)
          {
            metadata.labels.vmalert = "logs";
            spec.groups = [
              {
                name = "falco";
                type = "vlogs";
                interval = "5m";
                # See cilium's policy-denied-flows: aligned timestamps trip vmsingle's cache offset.
                eval_alignment = false;
                rules = [
                  {
                    # Notice and below (e.g. a shell in a container) stay in the logs only;
                    # kubectl exec already alerts from the k8s audit log.
                    alert = "FalcoAlert";
                    expr = lib.concatStringsSep " | " [
                      "k8s.namespace.name:=${namespace} k8s.container.name:=falco priority:in(Emergency,Alert,Critical,Error,Warning)"
                      "rename hostname as host, output_fields.k8s.ns.name as pod_namespace, output_fields.k8s.pod.name as pod, output_fields.proc.exepath as exe"
                      "stats by (rule, priority, host, pod_namespace, pod, exe) count() as events"
                    ];
                    labels.severity = "warning";
                    annotations.summary = "{{ $labels.host }}: {{ $labels.rule }} ({{ $labels.priority }}) {{ if $labels.pod }}in {{ $labels.pod_namespace }}/{{ $labels.pod }}{{ else }}on the host{{ end }}, {{ $labels.exe }}, {{ $value }} events in 5m";
                  }
                ];
              }
            ];
          };

      applications.falco = {
        inherit namespace;
        flux.dependsOn = [ "grafana-operator" ];

        resources.grafanaDashboards =
          let
            dashboard = json: {
              instanceSelector.matchLabels.dashboards = "grafana";
              allowCrossNamespaceImport = true;
              inherit json;
            };
            logsDatasource = {
              type = "victoriametrics-logs-datasource";
              uid = "vm-logs";
            };
            events = "k8s.namespace.name:=${namespace} k8s.container.name:=falco priority:*";
          in
          {
            # The chart's own: event and drop rates, rule matches, Falco's CPU and memory. It was
            # exported from Grafana Cloud: point its defaults at this Grafana's Prometheus.
            falco.spec =
              builtins.readFile "${charts.falcosecurity.falco}/dashboards/falco-dashboard.json"
              |>
                builtins.replaceStrings
                  [ ''"uid": "prometheus"'' ''"grafanacloud-issif-prom"'' ''"grafanacloud-prom"'' ]
                  [ ''"uid": "''${datasource}"'' ''"Prometheus"'' ''"VictoriaMetrics"'' ]
              |> dashboard;

            # What fired, from the alerts in VictoriaLogs.
            falco-events.spec = dashboard (
              builtins.toJSON {
                title = "Falco events";
                uid = "falco-events";
                time = {
                  from = "now-24h";
                  to = "now";
                };
                panels = [
                  {
                    type = "timeseries";
                    title = "Events by rule";
                    datasource = logsDatasource;
                    gridPos = {
                      h = 8;
                      w = 24;
                      x = 0;
                      y = 0;
                    };
                    targets = [
                      {
                        refId = "A";
                        datasource = logsDatasource;
                        editorMode = "code";
                        queryType = "statsRange";
                        expr = "${events} | stats by (rule, priority) count() as events";
                        legendFormat = "{{rule}} ({{priority}})";
                      }
                    ];
                    fieldConfig.defaults.custom = {
                      drawStyle = "bars";
                      fillOpacity = 80;
                      stacking.mode = "normal";
                    };
                  }
                  {
                    type = "logs";
                    title = "Events";
                    datasource = logsDatasource;
                    gridPos = {
                      h = 16;
                      w = 24;
                      x = 0;
                      y = 8;
                    };
                    targets = [
                      {
                        refId = "A";
                        datasource = logsDatasource;
                        editorMode = "code";
                        queryType = "instant";
                        expr = events;
                      }
                    ];
                    options = {
                      showTime = true;
                      wrapLogMessage = true;
                      enableLogDetails = true;
                      sortOrder = "Descending";
                    };
                  }
                ];
              }
            );
          };

        helm.releases.${release} = {
          chart = charts.falcosecurity.falco;
          values = {
            driver = {
              kind = "modern_ebpf";
              # Capabilities (BPF, PERFMON, SYS_RESOURCE, SYS_PTRACE) instead of a privileged container.
              modernEbpf.leastPrivileged = true;
              # Only the kmod driver needs building or downloading.
              loader.enabled = false;
            };

            collectors.containerEngine.engines = {
              docker.enabled = false;
              podman.enabled = false;
              containerd.enabled = false;
              lxc.enabled = false;
              libvirt_lxc.enabled = false;
              bpm.enabled = false;
              cri.sockets = [ containerdSocket ];
            };

            # The init container installs the pinned rules (and the chart's container plugin) at
            # pod start; Renovate bumps them, never a sidecar under a running Falco.
            falcoctl = {
              config.artifact.install.refs = [ "${rulesRef}:${rulesVersion}" ];
              artifact.follow.enabled = false;
            };
            # falcoctl's ConfigMap isn't in the chart's checksums: roll the pods on a bump.
            podAnnotations."home-ops/falco-rules" = rulesVersion;

            # The stock rules trust programs by FHS path, which NixOS doesn't have:
            # - systemd-executor reads PAM files and /etc/shadow when systemd starts a user's
            #   session; the stock `systemd_sensitive_file_readers` expects /usr/lib/systemd.
            # - Every activation (switch, dry-activate) reads /etc/shadow to sync users.
            customRules."nixos.yaml" = ''
              - macro: user_known_read_sensitive_files_activities
                condition: >
                  (proc.pname=systemd and proc.exepath glob "/nix/store/*-systemd-*/lib/systemd/systemd-executor")
                  or (proc.pname in (activate, dry-activate)
                      and proc.exepath glob "/nix/store/*-perl-*/bin/perl"
                      and proc.cmdline glob "perl -w /nix/store/*-update-users-groups.pl /nix/store/*-users-groups.json")
                override:
                  condition: replace
            '';

            falco = {
              json_output = true;
              # Debug and Informational rules are telemetry, not detection.
              priority = "notice";
              # No syslog daemon in the container; stdout is collected.
              syslog_output.enabled = false;
              log_syslog = false;
            };

            # Event drops and per-rule counters, to tell a quiet Falco from a blind one.
            metrics = {
              enabled = true;
              interval = "1m";
            };
            serviceMonitor.create = true;

            resources = {
              requests = {
                cpu = "100m";
                memory = "256Mi";
              };
              limits.memory = "1Gi";
            };
          };
        };

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          falco = mkPolicy podLabels {
            ingress = [ (scrapeIngress [ webPort ]) ];
            # falcoctl's index, the rules and container plugin from ghcr.io, and Sigstore's
            # trust root to verify their cosign signatures (the Rekor proof is in the signature).
            egress = [
              (fqdnEgress
                [
                  "falcosecurity.github.io"
                  "ghcr.io"
                  "pkg-containers.githubusercontent.com"
                  "tuf-repo-cdn.sigstore.dev"
                ]
                [ 443 ]
              )
            ];
          };
        };
      };
    };
}
