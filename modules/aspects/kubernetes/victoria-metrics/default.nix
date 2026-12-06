{ den, lib, ... }:
{
  # Host ports vmagent scrapes: node-exporter on every node, and the
  # control-plane components of the static scrapes below.
  den.aspects.kubernetes.victoria-metrics.firewall-ports =
    { cluster, ... }:
    [
      {
        port = 9100;
        protocol = "TCP";
        description = "node-exporter";
        from = [ "cluster" ];
      }
      {
        port = 10259;
        protocol = "TCP";
        description = "kube-scheduler metrics";
        from = [ "cluster" ];
        controlPlane = true;
      }
      {
        port = 10257;
        protocol = "TCP";
        description = "kube-controller-manager metrics";
        from = [ "cluster" ];
        controlPlane = true;
      }
    ]
    ++ lib.optional (cluster.k3s.datastore == "etcd") {
      port = 2381;
      protocol = "TCP";
      description = "etcd metrics";
      from = [ "cluster" ];
      controlPlane = true;
    };

  den.aspects.kubernetes.victoria-metrics.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      config,
      lib,
      k3s-nodes ? [ ],
      ...
    }:
    let
      # The claims the operator makes from spec.storage, named after the
      # VMSingle and VLSingle: spec.storage is their whole PVC spec, a
      # dataSourceRef included, read only when the claim is created.
      kopiurBackups =
        if cluster.includesAspect den.aspects.kubernetes.kopiur then
          [
            "vmsingle-victoria-metrics"
            "vlsingle-victoria-metrics"
          ]
          |> map (
            claim:
            cluster.methods.mkKopiurBackup {
              name = claim;
              existingClaim = claim;
              r2 = false;
            }
          )
          |> lib.foldl' lib.recursiveUpdate { }
        else
          {
            snapshotPolicies = { };
            restores = { };
          };
      restoredFrom =
        claim:
        lib.optionalAttrs (kopiurBackups.restores ? ${claim}) {
          dataSourceRef = {
            apiGroup = "kopiur.home-operations.com";
            kind = "Restore";
            name = claim;
          };
        };

      # Control-plane ports only exist on servers.
      k3sNodeAddresses =
        k3s-nodes |> lib.filter (n: n.address != null && n.role == "server") |> map (n: n.address);

      # k3s runs every control-plane component in one process, and each of
      # their ports serves that process's whole metric registry (~80k series,
      # mostly apiserver_*). Only the apiserver job keeps all of it; the others
      # keep their own families plus the process-level ones their dashboards use.
      processMetrics = "rest_client|process|go";

      # That registry outgrows vmagent's default 16 MiB limit: its apiserver
      # histograms gain series until k3s restarts. The limit applies to the
      # raw body, before any metricRelabelConfigs.
      maxScrapeSize = "64MiB";

      mkStaticScrapeEndpoint =
        {
          job,
          port,
          keep,
        }:
        {
          targets = map (address: "${address}:${toString port}") k3sNodeAddresses;
          labels.job = job;
          bearerTokenFile = "/var/run/secrets/kubernetes.io/serviceaccount/token";
          scheme = "https";
          tlsConfig.insecureSkipVerify = true;
          max_scrape_size = maxScrapeSize;
          metricRelabelConfigs = [
            {
              action = "keep";
              sourceLabels = [ "__name__" ];
              regex = "(${keep}|${processMetrics})_.*";
            }
          ];
        };

      parentRefs = [
        {
          group = "gateway.networking.k8s.io";
          kind = "Gateway";
          name = "apps";
          namespace = "envoy-gateway-system";
          sectionName = "https";
        }
      ];
      mkRoute = hostname: {
        enabled = true;
        inherit parentRefs;
        hostnames = [ hostname ];
      };

      # Routes declared here instead of by the chart, so the MCP servers
      # (mcp.nix) can add their rules to them. They keep the chart's
      # <component>-victoria-metrics names. OIDC covers only their `app` rule.
      ownRoutes = {
        vmsingle = {
          host = "metrics";
          port = 8428;
        };
        vlsingle = {
          host = "logs";
          port = 9428;
        };
      };
      appRule = "app";

      # Logs → metrics: the line's pod's CPU and memory in Explore.
      # Grafana substitutes ${__value.raw} after escaping; pod names are URL-safe.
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

      # vmalert's generatorURL (the link in HA's alert notifications): the rule's
      # expression in Explore from when it went pending. Fully percent-encoded:
      # the chart's default leaves `left={"datasource":…}` raw, and the iOS app
      # re-encodes that, %22 included, into JSON Grafana rejects. The {{"{{"}}
      # survive the chart's tpl; vmalert then fills .Expr and .ActiveAt.
      alertSource =
        "explore?schemaVersion=1&orgId=1&panes="
        + (
          {
            alert = {
              datasource = "vm-metrics";
              queries = [
                {
                  refId = "A";
                  datasource = {
                    type = "victoriametrics-metrics-datasource";
                    uid = "vm-metrics";
                  };
                  expr = "__EXPR__";
                }
              ];
              range = {
                from = "__FROM__";
                to = "now";
              };
            };
          }
          |> builtins.toJSON
          |> lib.escapeURL
          |>
            builtins.replaceStrings
              [ "%22__EXPR__%22" "__FROM__" ]
              [
                ''{{"{{"}} .Expr|jsonEscape|queryEscape {{"}}"}}''
                ''{{"{{"}} .ActiveAt.UnixMilli {{"}}"}}''
              ]
        );
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "victoria-metrics";
          chart = charts.victoriametrics.victoria-metrics-k8s-stack;
          kindFilter = [
            "VMStaticScrape"
            "VMServiceScrape"
            "VMPodScrape"
            "VMRule"
            "VMProbe"
          ];
        })
      ];

      # Full backups of both claims to kopiur's local repository only (too
      # big and too easily rebuilt for r2), and restores from it.
      imports = lib.optional (kopiurBackups.snapshotPolicies != { } || kopiurBackups.restores != { }) {
        applications.victoria-metrics = {
          # The kopiur webhook admits the backup objects.
          flux.dependsOn = [ "kopiur-config" ];
          resources = kopiurBackups;
        };
      };

      # node-exporter runs in the host's network and PID namespaces.
      podSecurity.namespaces.monitoring = "privileged";

      applications.victoria-metrics = {
        namespace = "monitoring";
        # The operator webhook's certificate.
        flux.dependsOn = [ "cert-manager" ];

        resources.ciliumNetworkPolicies =
          with cluster.methods.netpol;
          let
            app = name: { "app.kubernetes.io/name" = name; };
          in
          {
            monitoring-internal.spec = {
              endpointSelector = { };
              ingress = [ { fromEndpoints = [ { } ]; } ];
              egress = [ { toEndpoints = [ { } ]; } ];
            };
            victoria-metrics-operator = mkPolicy (app "victoria-metrics-operator") {
              ingress = [ (webhookIngress 9443) ];
              egress = [ apiserverEgress ];
            };
            kube-state-metrics = mkPolicy (app "kube-state-metrics") {
              egress = [ apiserverEgress ];
            };
            victoria-metrics-sync-job = mkPolicy (app "victoria-metrics-k8s-stack") {
              egress = [
                apiserverEgress
                (fqdnEgress [ "raw.githubusercontent.com" ] [ 443 ])
              ];
            };
            vmagent = mkPolicy (app "vmagent") { egress = [ clusterEgress ]; };
            # Queried by the MCP servers (mcp.nix).
            vmsingle = mkPolicy (app "vmsingle") {
              ingress = [
                (gatewayIngress 8428)
                (fromPods (app "mcp-victoriametrics") [ 8428 ])
              ];
            };
            # Hosts' logs come in through victoria-metrics-hosts (hosts.nix).
            vlsingle = mkPolicy (app "vlsingle") {
              ingress = [
                (gatewayIngress 9428)
                (fromPods (app "mcp-victorialogs") [ 9428 ])
              ];
            };
            vmalert = mkPolicy (app "vmalert") { ingress = [ (gatewayIngress 8080) ]; };
            # Their config-reloader sidecars watch the config Secret.
            vmalertmanager = mkPolicy (app "vmalertmanager") { egress = [ apiserverEgress ]; };
            vmauth = mkPolicy (app "vmauth") { egress = [ apiserverEgress ]; };
          };

        helm.releases.victoria-metrics = {
          chart = charts.victoriametrics.victoria-metrics-k8s-stack;
          values = {
            grafana.enabled = false;

            fullnameOverride = "victoria-metrics";

            victoria-metrics-operator = {
              admissionWebhooks.certManager.enabled = true;
              # One replica, no leader election (lease renewals were most of
              # etcd's writes): comes after the chart's own --leader-elect.
              # Recreate keeps an update from running two at once.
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
              # A pre-delete Helm hook deleting every VM resource in the namespace.
              crds.cleanup.enabled = false;
            };

            syncJob.resources.requests = {
              cpu = "10m";
              memory = "64Mi";
            };

            kubelet.vmScrapes.kubelet.spec.max_scrape_size = maxScrapeSize;

            # The kubelet port of a k3s server serves the same whole-process
            # registry as the apiserver job; drop the other components'
            # families there. A list replaces the chart's, so its three
            # default entries are restated.
            kubelet.vmScrapes.kubelet.spec.metricRelabelConfigs = [
              {
                action = "labeldrop";
                regex = "(uid)";
              }
              {
                action = "labeldrop";
                regex = "(id|name)";
              }
              {
                action = "drop";
                source_labels = [ "__name__" ];
                regex = "(rest_client_request_duration_seconds_bucket|rest_client_request_duration_seconds_sum|rest_client_request_duration_seconds_count)";
              }
              {
                action = "drop";
                source_labels = [ "__name__" ];
                regex = "(apiserver|etcd|scheduler|apiextensions|workqueue)_.*";
              }
            ];

            kube-state-metrics.resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "128Mi";
            };

            prometheus-node-exporter = {
              resources = {
                requests = {
                  cpu = "10m";
                  memory = "32Mi";
                };
                limits.memory = "64Mi";
              };
              # A list replaces the chart's, so its two args are restated. The
              # textfile directory is the host's /run/node-exporter
              # (nixos/services/k3s/disk-power-mode.nix), through the chart's
              # host-root mount.
              extraArgs = [
                "--collector.filesystem.mount-points-exclude=^/(dev|proc|sys|var/lib/docker/.+|var/lib/kubelet/.+)($|/)"
                "--collector.filesystem.fs-types-exclude=^(autofs|binfmt_misc|bpf|cgroup2?|configfs|debugfs|devpts|devtmpfs|fusectl|hugetlbfs|iso9660|mqueue|nsfs|overlay|proc|procfs|pstore|rpc_pipefs|securityfs|selinuxfs|squashfs|erofs|sysfs|tracefs)$"
                "--collector.textfile.directory=/host/root/run/node-exporter"
                "--log.format=json"
              ];
            };

            defaultDashboards = {
              grafanaOperator.enabled = true;
              dashboards = {
                grafana-overview.enabled = true;
                victorialogs-cluster.enabled = true;
                victorialogs-single-node.enabled = true;
              };
            };

            external.grafana.host = "https://${cluster.methods.mkAppHostname "grafana"}";

            # CoreDNS is now scraped via its own chart's ServiceMonitor
            # (modules/aspects/kubernetes/coredns/default.nix).
            coreDns.enabled = false;

            # vmScrape=null drops the chart's own broken scrape config (see
            # the VMStaticScrape below) while keeping the mixin alert rules.
            kubeScheduler = {
              enabled = true;
              vmScrape = null;
            };
            kubeControllerManager = {
              enabled = true;
              vmScrape = null;
            };
            kubeEtcd = {
              enabled = cluster.k3s.datastore == "etcd";
              vmScrape = null;
            };

            # Rules that are empty by design here: no container sets a CPU limit,
            # count:up0 is empty while every target is up, and the scheduler
            # quantiles are NaN (dropped) unless a pod was scheduled in the last 5m.
            defaultRules = {
              groups = {
                "k8s.rules.container_cpu_limits".enabled = false;
                "kube-prometheus-general.rules".rules."count:up0".enabled = false;
              };
              rules.RecordingRulesNoData.spec.expr = ''sum(vmalert_recording_rules_last_evaluation_samples{group!="kube-scheduler.rules"}) without(id) < 1'';
            };

            vmsingle = {
              spec = {
                logFormat = "json";
                retentionPeriod = "30d";
                # 15 days of data filled 5Gi and put the storage in read-only mode.
                storage = {
                  storageClassName = cluster.storage.replicatedClass;
                  accessModes = [ "ReadWriteOncePod" ];
                  resources.requests.storage = "10Gi";
                }
                // restoredFrom "vmsingle-victoria-metrics";
                resources = {
                  requests = {
                    cpu = "200m";
                    memory = "1536Mi";
                  };
                  limits.memory = "2Gi";
                };
              };
            };

            vmalert = {
              spec = {
                logFormat = "json";
                extraArgs."external.alert.source" = alertSource;
                configReloaderExtraArgs.loggerFormat = "json";
                resources = {
                  requests = {
                    cpu = "10m";
                    memory = "64Mi";
                  };
                  limits.memory = "128Mi";
                };
              };
              route = mkRoute (cluster.methods.mkAppHostname "vmalert");
            };

            vlsingle = {
              enabled = true;
              spec = {
                logFormat = "json";
                retentionPeriod = "30d";
                storage = {
                  storageClassName = cluster.storage.replicatedClass;
                  accessModes = [ "ReadWriteOncePod" ];
                  resources.requests.storage = "5Gi";
                }
                // restoredFrom "vlsingle-victoria-metrics";
                resources = {
                  requests = {
                    cpu = "10m";
                    memory = "512Mi";
                  };
                  limits.memory = "1Gi";
                };
              };
            };

            # No CPU limit: the operator's default 200m throttled vmagent
            # in ~30% of CFS periods at 60m average use.
            vmagent.spec = {
              logFormat = "json";
              # The CR's logFormat doesn't reach the config reloader.
              configReloaderExtraArgs.loggerFormat = "json";
              resources = {
                requests = {
                  cpu = "100m";
                  memory = "384Mi";
                };
                limits.memory = "512Mi";
              };
            };

            internal.vmauth.spec = {
              logFormat = "json";
              configReloaderExtraArgs.loggerFormat = "json";
              resources = {
                requests = {
                  cpu = "10m";
                  memory = "32Mi";
                };
                limits.memory = "64Mi";
              };
            };

            alertmanager.spec = {
              logFormat = "json";
              configReloaderExtraArgs.loggerFormat = "json";
              resources = {
                requests = {
                  cpu = "10m";
                  memory = "64Mi";
                };
                limits.memory = "128Mi";
              };
            };
          };

          # The chart's apiserver endpoints, plus max_scrape_size. Composes
          # with the default transformer, which a release's own replaces.
          transformer =
            manifests:
            config.nixidy.defaults.helm.transformer manifests
            |> map (
              m:
              if m.kind == "VMServiceScrape" && m.metadata.name == "victoria-metrics-kube-api-server" then
                lib.updateManyAttrsByPath [
                  {
                    path = [
                      "spec"
                      "endpoints"
                    ];
                    update = map (e: e // { max_scrape_size = maxScrapeSize; });
                  }
                ] m
              else
                m
            );
        };

        resources.vmStaticScrapes.k3s-control-plane.spec.targetEndpoints = [
          (mkStaticScrapeEndpoint {
            job = "kube-scheduler";
            port = 10259;
            keep = "scheduler";
          })
          (mkStaticScrapeEndpoint {
            job = "kube-controller-manager";
            port = 10257;
            keep = "workqueue|node_collector|garbagecollector|pv_collector|[a-z_]+_controller|root_ca_cert_publisher";
          })
        ]
        # --etcd-expose-metrics serves plain HTTP on 2381; 2379 wants a client cert.
        ++ lib.optional (cluster.k3s.datastore == "etcd") {
          targets = map (address: "${address}:2381") k3sNodeAddresses;
          labels.job = "kube-etcd";
        };

        # The sync job, a post-install/upgrade Helm hook rendered as a plain
        # Job, creates the chart's dashboards and rules from this ConfigMap.
        # Hashing it into the template makes Flux recreate the Job, and so
        # rerun it, when the ConfigMap changes.
        resources.jobs.victoria-metrics-sync-job.spec.template.metadata.annotations."checksum/config" =
          let
            configMap =
              lib.findFirst (o: o.kind == "ConfigMap" && o.metadata.name == "victoria-metrics-sync-job-config")
                (throw "victoria-metrics-sync-job-config not rendered")
                config.applications.victoria-metrics.helm.releases.victoria-metrics.objects;
          in
          configMap.data |> builtins.toJSON |> builtins.hashString "sha256";

        resources.httpRoutes = lib.mapAttrs' (
          name:
          { host, port }:
          lib.nameValuePair "${name}-victoria-metrics" {
            spec = {
              inherit parentRefs;
              hostnames = [ (cluster.methods.mkAppHostname host) ];
              rules = [
                {
                  name = appRule;
                  matches = [
                    {
                      path = {
                        type = "PathPrefix";
                        value = "/";
                      };
                    }
                  ];
                  backendRefs = [
                    {
                      group = "";
                      kind = "Service";
                      name = "${name}-victoria-metrics";
                      inherit port;
                      weight = 1;
                    }
                  ];
                }
              ];
            };
          }
        ) ownRoutes;

        # Every route is named <component>-victoria-metrics.
        imports = lib.mapAttrsToList (
          name: host:
          cluster.methods.mkOidcAuth {
            inherit name;
            httpRouteName = "${name}-victoria-metrics";
            sectionName = if ownRoutes ? ${name} then appRule else null;
            hostname = cluster.methods.mkAppHostname host;
            group = "admins";
          }
        ) (lib.mapAttrs (_: route: route.host) ownRoutes // { vmalert = "vmalert"; });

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

        resources.grafanaDatasources.vm-logs.spec = {
          uid = "vm-logs";
          instanceSelector.matchLabels.dashboards = "grafana";
          datasource = {
            name = "VictoriaLogs";
            type = "victoriametrics-logs-datasource";
            access = "proxy";
            url = "http://vlsingle-victoria-metrics.monitoring.svc:9428";
            jsonData = {
              # The OTel collector's field names (opentelemetry-collector/default.nix).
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

        # node_disk_ata_power_mode (nixos/services/k3s/disk-power-mode.nix) over
        # time: each disk's state, its share of time spun down and its spin-ups.
        resources.grafanaDashboards.disk-power-mode.spec = {
          instanceSelector.matchLabels.dashboards = "grafana";
          json =
            let
              datasource = {
                type = "victoriametrics-metrics-datasource";
                uid = "vm-metrics";
              };
              selector = ''node_disk_ata_power_mode{instance=~"$instance"}'';
              legendFormat = "{{device}} ({{instance}})";
              # 0 standby, 0x80-0x83 idle, 0xff active or idle.
              stateMappings = [
                {
                  type = "value";
                  options = {
                    "0" = {
                      text = "Standby";
                      color = "blue";
                      index = 0;
                    };
                    "255" = {
                      text = "Active or idle";
                      color = "orange";
                      index = 2;
                    };
                  }
                  // lib.genAttrs [ "128" "129" "130" "131" ] (_: {
                    text = "Idle";
                    color = "yellow";
                    index = 1;
                  });
                }
              ];
              barGauge =
                {
                  id,
                  title,
                  expr,
                  x,
                  defaults,
                }:
                {
                  inherit id title datasource;
                  type = "bargauge";
                  gridPos = {
                    inherit x;
                    y = 10;
                    w = 12;
                    h = 8;
                  };
                  targets = [
                    {
                      inherit datasource expr legendFormat;
                      refId = "A";
                      instant = true;
                    }
                  ];
                  options = {
                    orientation = "horizontal";
                    displayMode = "basic";
                    reduceOptions.calcs = [ "lastNotNull" ];
                  };
                  fieldConfig = {
                    inherit defaults;
                    overrides = [ ];
                  };
                };
            in
            builtins.toJSON {
              uid = "disk-power-mode";
              title = "Disk power mode";
              tags = [ "node-exporter" ];
              schemaVersion = 39;
              time = {
                from = "now-24h";
                to = "now";
              };
              templating.list = [
                {
                  name = "instance";
                  label = "Instance";
                  type = "query";
                  inherit datasource;
                  query = "label_values(node_disk_ata_power_mode, instance)";
                  refresh = 2;
                  multi = true;
                  includeAll = true;
                  current = {
                    text = "All";
                    value = "$__all";
                  };
                }
              ];
              panels = [
                {
                  id = 1;
                  title = "Power mode";
                  type = "state-timeline";
                  inherit datasource;
                  gridPos = {
                    x = 0;
                    y = 0;
                    w = 24;
                    h = 10;
                  };
                  targets = [
                    {
                      inherit datasource legendFormat;
                      refId = "A";
                      expr = selector;
                    }
                  ];
                  options = {
                    mergeValues = true;
                    showValue = "never";
                    rowHeight = 0.8;
                  };
                  fieldConfig = {
                    defaults = {
                      # Not "thresholds": with mergeValues, Grafana then merges
                      # by threshold step and ignores the mappings.
                      color = {
                        mode = "fixed";
                        fixedColor = "text";
                      };
                      mappings = stateMappings;
                    };
                    overrides = [ ];
                  };
                }
                (barGauge {
                  id = 2;
                  title = "Time in standby";
                  expr = "avg_over_time((${selector} == bool 0)[$__range:1m])";
                  x = 0;
                  defaults = {
                    unit = "percentunit";
                    min = 0;
                    max = 1;
                    color.mode = "fixed";
                    color.fixedColor = "blue";
                  };
                })
                (barGauge {
                  id = 3;
                  title = "Spin-ups";
                  # Standby to anything else.
                  expr = "increases_over_time((${selector} != bool 0)[$__range:1m])";
                  x = 12;
                  defaults = {
                    unit = "short";
                    decimals = 0;
                    color.mode = "fixed";
                    color.fixedColor = "orange";
                  };
                })
              ];
            };
        };
      };
    };
}
