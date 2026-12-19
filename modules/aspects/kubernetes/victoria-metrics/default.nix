{ den, lib, ... }:
{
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
      # spec.storage is read only when the claim is created.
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

      k3sNodeAddresses =
        k3s-nodes |> lib.filter (n: n.address != null && n.role == "server") |> map (n: n.address);

      # Every k3s control-plane port serves the whole process registry (~80k series).
      processMetrics = "rest_client|process|go";

      # That registry outgrows vmagent's default 16 MiB scrape limit.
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

      # OIDC covers only the `app` rule.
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

      # Fully percent-encoded: the iOS app re-encodes the chart's default into JSON Grafana rejects.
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

      # kopiur's local repository only: too big and easily rebuilt for r2.
      imports = lib.optional (kopiurBackups.snapshotPolicies != { } || kopiurBackups.restores != { }) {
        applications.victoria-metrics = {
          flux.dependsOn = [ "kopiur-config" ];
          resources = kopiurBackups;
        };
      };

      podSecurity.namespaces.monitoring = "privileged";

      applications.victoria-metrics = {
        namespace = "monitoring";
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
            vmsingle = mkPolicy (app "vmsingle") {
              ingress = [
                (gatewayIngress 8428)
                (fromPods (app "mcp-victoriametrics") [ 8428 ])
              ];
            };
            vlsingle = mkPolicy (app "vlsingle") {
              ingress = [
                (gatewayIngress 9428)
                (fromPods (app "mcp-victorialogs") [ 9428 ])
              ];
            };
            vmalert = mkPolicy (app "vmalert") { ingress = [ (gatewayIngress 8080) ]; };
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
              # A pre-delete Helm hook deleting every VM resource in the namespace.
              crds.cleanup.enabled = false;
            };

            syncJob.resources.requests = {
              cpu = "10m";
              memory = "64Mi";
            };

            kubelet.vmScrapes.kubelet.spec.max_scrape_size = maxScrapeSize;

            # A list replaces the chart's, so its defaults are restated.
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
              extraArgs = [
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

            coreDns.enabled = false;

            # vmScrape=null drops the chart's broken scrape config but keeps its alert rules.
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
                # LogsQL rules (logs.nix) run on their own VMAlert. A nil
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

            # No CPU limit: the operator's default throttled vmagent.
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

        # Hashing the ConfigMap into the sync Job makes Flux rerun it on change.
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

        resources.grafanaDashboards.disk-power-mode.spec = {
          instanceSelector.matchLabels.dashboards = "grafana";
          json =
            let
              datasource = {
                type = "victoriametrics-metrics-datasource";
                uid = "vm-metrics";
              };
              # One series per disk: node-exporter's pod (and with it the
              # `pod` label) changes whenever it's recreated.
              selector = ''max by (instance, device) (node_disk_ata_power_mode{instance=~"$instance"})'';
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
