# Grafana's dashboards on VictoriaMetrics: the alert dashboard every alert
# links to, the disks' power mode, and the upstream ones (_upstream-dashboards.nix).
{ den, ... }:
{
  den.aspects.kubernetes.monitoring.grafana-operator.k8s-manifests =
    {
      cluster,
      lib,
      pkgs,
      ...
    }:
    let
      upstream = import ./_upstream-dashboards.nix {
        inherit lib;
        sources = pkgs.callPackage ../_upstream-sources.nix { };
      };
      includes = aspect: cluster.includesAspect den.aspects.kubernetes.monitoring.${aspect};
    in
    lib.mkMerge [
      (lib.mkIf (includes "victoria-logs") {
        applications.grafana-operator.imports = [ upstream.victoria-logs ];
      })
      (lib.mkIf (includes "victoria-metrics") {
        applications.grafana-operator = {
          imports = [ upstream.victoria-metrics ];

          # Every alert's link (../_alert-link.nix): what's firing, its history, and the rule's
          # query, as series (metrics rules) or the matching log lines (LogsQL rules, from ../victoria-logs/alerting.nix).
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
                # proxy, the logs one (../victoria-logs/alerting.nix) directly. Each links to its rule. Its state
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
      })
    ];
}
