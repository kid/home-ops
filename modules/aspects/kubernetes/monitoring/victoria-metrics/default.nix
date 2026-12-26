{ den, lib, ... }:
{
  den.aspects.kubernetes.monitoring.victoria-metrics.firewall-ports =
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

  den.aspects.kubernetes.monitoring.victoria-metrics.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      lib,
      pkgs,
      k3s-nodes ? [ ],
      ...
    }:
    let
      # spec.storage is read only when the claim is created.
      kopiurBackups =
        if cluster.includesAspect den.aspects.kubernetes.kopiur-system.kopiur then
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
        vmalert = {
          host = "vmalert";
          port = 8080;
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

      alertSource = import ./_alert-link.nix "var-promql={{ .Expr|queryEscape }}";

      sources = pkgs.callPackage ./_sources.nix { };

      # The operator's VMServiceScrape and Service names follow the release's.
      release = "victoria-metrics";
      vmsingleUrl = "http://vmsingle-victoria-metrics.monitoring.svc.cluster.local.:8428";

      # The kubelet's endpoints, one VMNodeScrape each: their job label is the
      # upstream rules' and dashboards' `kubelet`.
      mkKubeletScrape = extra: {
        spec = {
          scheme = "https";
          interval = "30s";
          scrapeTimeout = "5s";
          honorLabels = true;
          honorTimestamps = false;
          bearerTokenFile = "/var/run/secrets/kubernetes.io/serviceaccount/token";
          tlsConfig = {
            caFile = "/var/run/secrets/kubernetes.io/serviceaccount/ca.crt";
            insecureSkipVerify = true;
          };
          selector = { };
          relabelConfigs = [
            {
              action = "labelmap";
              regex = "__meta_kubernetes_node_label_(.+)";
            }
            {
              sourceLabels = [ "__metrics_path__" ];
              targetLabel = "metrics_path";
            }
            {
              targetLabel = "job";
              replacement = "kubelet";
            }
          ];
          metricRelabelConfigs = [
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
          ]
          ++ extra.metricRelabelConfigs or [ ];
        }
        // removeAttrs extra [ "metricRelabelConfigs" ];
      };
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

        helm.releases.victoria-metrics-operator = {
          name = release;
          chart = charts.victoriametrics.victoria-metrics-operator;
          values = {
            crds.plain = true;
            # The default version of every component the operator runs: the
            # rules' and dashboards' releases (_sources.nix).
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

        helm.releases.kube-state-metrics = {
          name = release;
          chart = charts.prometheus-community.kube-state-metrics;
          values.resources = {
            requests = {
              cpu = "10m";
              memory = "64Mi";
            };
            limits.memory = "128Mi";
          };
        };

        helm.releases.prometheus-node-exporter = {
          name = release;
          chart = charts.prometheus-community.prometheus-node-exporter;
          values = {
            # The scrape's job label, which the upstream rules and dashboards select on.
            service.labels.jobLabel = "node-exporter";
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
        };

        resources.vmSingles.victoria-metrics.spec = {
          logFormat = "json";
          retentionPeriod = "30d";
          extraArgs."vmalert.proxyURL" = "http://vmalert-victoria-metrics.monitoring.svc.cluster.local.:8080";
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

        resources.vlSingles.victoria-metrics.spec = {
          logFormat = "json";
          retentionPeriod = "30d";
          extraArgs."vmalert.proxyURL" = "http://vmalert-victoria-metrics.monitoring.svc.cluster.local.:8080";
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

        # No CPU limit: the operator's default throttled vmagent.
        resources.vmAgents.victoria-metrics.spec = {
          logFormat = "json";
          # The CR's logFormat doesn't reach the config reloader.
          configReloaderExtraArgs.loggerFormat = "json";
          extraArgs."promscrape.streamParse" = "true";
          scrapeInterval = "20s";
          selectAllByDefault = true;
          remoteWrite = [ { url = "${vmsingleUrl}/api/v1/write"; } ];
          resources = {
            requests = {
              cpu = "100m";
              memory = "384Mi";
            };
            limits.memory = "512Mi";
          };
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

        # VMSingle's buildinfo (no features) under the logs VMAlert's prefix
        # (logs.nix) reads as plain Prometheus to Grafana's rule UI, then the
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

        resources.vmNodeScrapes = {
          "${release}-kubelet" = mkKubeletScrape {
            max_scrape_size = maxScrapeSize;
            metricRelabelConfigs = [
              {
                action = "drop";
                source_labels = [ "__name__" ];
                regex = "(apiserver|etcd|scheduler|apiextensions|workqueue)_.*";
              }
            ];
          };
          "${release}-cadvisor" = mkKubeletScrape { path = "/metrics/cadvisor"; };
          "${release}-probes" = mkKubeletScrape { path = "/metrics/probes"; };
        };

        resources.vmServiceScrapes = {
          "${release}-kube-api-server".spec = {
            jobLabel = "component";
            namespaceSelector.matchNames = [ "default" ];
            selector.matchLabels = {
              component = "apiserver";
              provider = "kubernetes";
            };
            endpoints = [
              {
                port = "https";
                scheme = "https";
                max_scrape_size = maxScrapeSize;
                bearerTokenFile = "/var/run/secrets/kubernetes.io/serviceaccount/token";
                tlsConfig = {
                  caFile = "/var/run/secrets/kubernetes.io/serviceaccount/ca.crt";
                  serverName = "kubernetes";
                };
              }
            ];
          };
          "${release}-kube-state-metrics".spec = {
            jobLabel = "app.kubernetes.io/name";
            selector.matchLabels = {
              "app.kubernetes.io/instance" = release;
              "app.kubernetes.io/name" = "kube-state-metrics";
            };
            endpoints = [
              {
                port = "http";
                honorLabels = true;
                metricRelabelConfigs = [
                  {
                    action = "labeldrop";
                    regex = "(uid|container_id|image_id)";
                  }
                ];
              }
            ];
          };
          "${release}-prometheus-node-exporter".spec = {
            jobLabel = "jobLabel";
            selector.matchLabels = {
              "app.kubernetes.io/instance" = release;
              "app.kubernetes.io/name" = "prometheus-node-exporter";
            };
            endpoints = [
              {
                port = "metrics";
                metricRelabelConfigs = [
                  {
                    action = "drop";
                    source_labels = [ "mountpoint" ];
                    regex = "/var/lib/kubelet/pods.+";
                  }
                ];
              }
            ];
          };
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

        imports =
          lib.mapAttrsToList (
            name:
            { host, ... }:
            cluster.methods.mkOidcAuth {
              inherit name;
              httpRouteName = "${name}-victoria-metrics";
              sectionName = appRule;
              hostname = cluster.methods.mkAppHostname host;
              group = "admins";
            }
          ) ownRoutes
          ++ [ (import ./_upstream.nix { inherit lib sources; }) ];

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

        # Every alert's link (_alert-link.nix): what's firing, its history, and the rule's
        # query, as series (metrics rules) or the matching log lines (LogsQL rules, from logs.nix).
        # A v2 dashboard (GrafanaManifest; GrafanaDashboard takes v1 only): rows can hide
        # themselves, here the rule query's when the link set none.
        yamls = [
          (
            let
              datasource = {
                type = "victoriametrics-metrics-datasource";
                uid = "vm-metrics";
              };
              logsDatasource = {
                type = "victoriametrics-logs-datasource";
                uid = "vm-logs";
              };
              states = [
                "firing"
                "pending"
              ];
              # Watchdog always fires, by design. Empty unless `state` is selected.
              alerts =
                state:
                ''max by (alertname) (ALERTS{alertname=~"$alertname", alertname!="Watchdog", alertstate="${state}", alertstate=~"$state"})'';
              # Rules from every Prometheus-type datasource: the main VMAlert through vmsingle's
              # proxy, the logs one (logs.nix) directly. Each links to its rule. Its state
              # filter takes no variable, so `state` filters the history only.
              alertList = panel {
                id = 1;
                title = "Alerts";
                group = "alertlist";
                options = {
                  viewMode = "list";
                  groupMode = "default";
                  groupBy = [ ];
                  maxItems = 50;
                  sortOrder = 3;
                  dashboardAlerts = false;
                  alertName = "";
                  alertInstanceLabelFilter = ''{alertname=~"''${alertname:regex}", alertname!="Watchdog"}'';
                  datasource = "";
                  folder = {
                    uid = "";
                    title = "";
                  };
                  showInstances = true;
                  showInactiveAlerts = false;
                  stateFilter = {
                    firing = true;
                    pending = true;
                    error = true;
                    recovering = false;
                    noData = false;
                    normal = false;
                  };
                };
              };
              # Set only by the link; the dropdown doesn't change them. Blank hides the panel's row.
              ruleQueries = [
                "promql"
                "logsql"
              ];

              query = ds: spec: {
                kind = "PanelQuery";
                spec = {
                  refId = "A";
                  hidden = false;
                  query = {
                    kind = "DataQuery";
                    group = ds.type;
                    version = "v0";
                    datasource.name = ds.uid;
                    inherit spec;
                  };
                };
              };
              panel =
                {
                  id,
                  title,
                  group,
                  description ? "",
                  queries ? [ ],
                  options ? { },
                  defaults ? { },
                }:
                {
                  kind = "Panel";
                  spec = {
                    inherit id title description;
                    links = [ ];
                    data = {
                      kind = "QueryGroup";
                      spec = {
                        inherit queries;
                        transformations = [ ];
                        queryOptions = { };
                      };
                    };
                    vizConfig = {
                      kind = "VizConfig";
                      inherit group;
                      version = "";
                      spec = {
                        inherit options;
                        fieldConfig = {
                          inherit defaults;
                          overrides = [ ];
                        };
                      };
                    };
                  };
                };
              # One full-width panel per row: only rows can hide themselves.
              row =
                {
                  name,
                  height,
                  # A ConditionalRenderingVariable spec.
                  shownBy ? null,
                }:
                {
                  kind = "RowsLayoutRow";
                  spec = {
                    hideHeader = true;
                    collapse = false;
                    layout = {
                      kind = "GridLayout";
                      spec.items = [
                        {
                          kind = "GridLayoutItem";
                          spec = {
                            x = 0;
                            y = 0;
                            width = 24;
                            inherit height;
                            element = {
                              kind = "ElementReference";
                              inherit name;
                            };
                          };
                        }
                      ];
                    };
                  }
                  // lib.optionalAttrs (shownBy != null) {
                    conditionalRendering = {
                      kind = "ConditionalRenderingGroup";
                      spec = {
                        visibility = "show";
                        condition = "and";
                        items = [
                          {
                            kind = "ConditionalRenderingVariable";
                            spec = shownBy;
                          }
                        ];
                      };
                    };
                  };
                };
              ruleQueryShown = variable: {
                inherit variable;
                operator = "notEquals";
                value = "";
              };
            in
            builtins.toJSON {
              apiVersion = "grafana.integreatly.org/v1beta1";
              kind = "GrafanaManifest";
              metadata = {
                name = "alert";
                namespace = "monitoring";
              };
              spec = {
                instanceSelector.matchLabels.dashboards = "grafana";
                template = {
                  apiVersion = "dashboard.grafana.app/v2beta1";
                  kind = "Dashboard";
                  metadata.name = "alert";
                  spec = {
                    title = "Alert";
                    tags = [ "alerts" ];
                    annotations = [ ];
                    links = [ ];
                    cursorSync = "Off";
                    editable = true;
                    liveNow = false;
                    preload = false;
                    timeSettings = {
                      from = "now-24h";
                      to = "now";
                      autoRefresh = "";
                      autoRefreshIntervals = [
                        "1m"
                        "5m"
                        "15m"
                      ];
                      hideTimepicker = false;
                      fiscalYearStartMonth = 0;
                    };
                    variables = [
                      {
                        kind = "QueryVariable";
                        spec = {
                          name = "alertname";
                          label = "Alert";
                          hide = "dontHide";
                          refresh = "onTimeRangeChanged";
                          skipUrlSync = false;
                          query = {
                            kind = "DataQuery";
                            group = datasource.type;
                            version = "v0";
                            datasource.name = datasource.uid;
                            spec.__legacyStringValue = ''label_values(ALERTS{alertname!="Watchdog"}, alertname)'';
                          };
                          regex = "";
                          sort = "disabled";
                          options = [ ];
                          multi = true;
                          includeAll = true;
                          allowCustomValue = true;
                          current = {
                            text = "All";
                            value = "$__all";
                          };
                        };
                      }
                      {
                        kind = "CustomVariable";
                        spec = {
                          name = "state";
                          label = "State";
                          query = lib.concatStringsSep "," states;
                          options = map (s: {
                            text = s;
                            value = s;
                          }) states;
                          multi = true;
                          includeAll = true;
                          allowCustomValue = false;
                          current = {
                            text = [ "All" ];
                            value = [ "$__all" ];
                          };
                          hide = "dontHide";
                          skipUrlSync = false;
                        };
                      }
                    ]
                    ++ map (name: {
                      kind = "TextVariable";
                      spec = {
                        inherit name;
                        query = "";
                        current = {
                          text = "";
                          value = "";
                        };
                        hide = "hideVariable";
                        skipUrlSync = false;
                      };
                    }) ruleQueries;
                    elements = {
                      firing = alertList;
                      history = panel {
                        id = 2;
                        title = "History";
                        group = "state-timeline";
                        queries = [
                          # 2 firing, 1 pending; firing wins when an alert's instances are both.
                          (query datasource {
                            expr = "${alerts "firing"} * 2 or ${alerts "pending"}";
                            legendFormat = "{{alertname}}";
                          })
                        ];
                        options = {
                          mergeValues = true;
                          showValue = "never";
                        };
                        defaults = {
                          # Not "thresholds": with mergeValues, Grafana then merges by threshold
                          # step and ignores the mappings (as in disk-power-mode).
                          color = {
                            mode = "fixed";
                            fixedColor = "text";
                          };
                          mappings = [
                            {
                              type = "value";
                              options = {
                                "1" = {
                                  text = "Pending";
                                  color = "yellow";
                                  index = 0;
                                };
                                "2" = {
                                  text = "Firing";
                                  color = "red";
                                  index = 1;
                                };
                              };
                            }
                          ];
                        };
                      };
                      rule-query = panel {
                        id = 3;
                        title = "Rule query";
                        description = "The linked metrics alert's query.";
                        group = "timeseries";
                        queries = [ (query datasource { expr = "$promql"; }) ];
                      };
                      rule-logs = panel {
                        id = 4;
                        title = "Rule logs";
                        description = "The log lines the linked logs alert counts.";
                        group = "logs";
                        queries = [
                          (query logsDatasource {
                            expr = "$logsql";
                            queryType = "instant";
                            editorMode = "code";
                          })
                        ];
                        options = {
                          showTime = true;
                          wrapLogMessage = true;
                          enableLogDetails = true;
                          sortOrder = "Descending";
                        };
                      };
                    };
                    layout = {
                      kind = "RowsLayout";
                      spec.rows = [
                        (row {
                          name = "firing";
                          height = 14;
                        })
                        (row {
                          name = "history";
                          # A row per alert that fired or pended in the range.
                          height = 16;
                        })
                        (row {
                          name = "rule-query";
                          height = 8;
                          shownBy = ruleQueryShown "promql";
                        })
                        (row {
                          name = "rule-logs";
                          height = 16;
                          shownBy = ruleQueryShown "logsql";
                        })
                      ];
                    };
                  };
                };
              };
            }
          )
        ];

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
