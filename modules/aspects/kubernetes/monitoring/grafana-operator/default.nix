_: {
  den.aspects.kubernetes.monitoring.grafana-operator.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      ...
    }:
    let
      uid = 10001;
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "grafana-operator";
          chart = charts.grafana.grafana-operator;
          kindFilter = [
            "Grafana"
            "GrafanaDashboard"
            "GrafanaDatasource"
          ];
        })
      ];

      applications.grafana-operator = {
        namespace = "monitoring";
        flux.dependsOn = [ "kopiur-config" ];

        # Grafana's SQLite database; plugins are downloaded again on startup.
        imports = [
          {
            resources = cluster.methods.mkKopiurBackup {
              name = "grafana";
              inherit uid;
              ignore = [ "/plugins" ];
            };
          }
        ];

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          grafana-operator = mkPolicy { "app.kubernetes.io/name" = "grafana-operator"; } {
            egress = [
              apiserverEgress
              (fqdnEgress [ "grafana.com" ] [ 443 ])
            ];
          };
          grafana = mkPolicy { app = "grafana"; } {
            ingress = [ (gatewayIngress 3000) ];
            egress = [
              gatewayEgress
              (fqdnEgress
                [
                  "grafana.com"
                  # grafana.com redirects plugin downloads here.
                  "storage.googleapis.com"
                ]
                [ 443 ]
              )
            ];
          };
        };

        helm.releases.grafana-operator = {
          chart = charts.grafana.grafana-operator;
          values = {
            serviceMonitor.enabled = true;
            # One replica, no leader election, to cut etcd writes.
            leaderElect = false;
            logging.encoder = "json";
            resources = {
              requests = {
                cpu = "10m";
                memory = "96Mi";
              };
              limits.memory = "192Mi";
            };
          };
        };

        resources.deployments.grafana-operator.spec.strategy.type = "Recreate";

        resources.grafanas.grafana.metadata.labels.dashboards = "grafana";

        resources.grafanas.grafana.spec = {
          config = {
            plugins = {
              allow_loading_unsigned_plugins = "victoriametrics-metrics-datasource,victoriametrics-logs-datasource";
              # Updating a bundled plugin fails on the read-only root (https://github.com/grafana/grafana/issues/132528).
              preinstall_auto_update = "false";
            };
            # Needed so the OIDC callback Grafana computes matches Kanidm's registered redirect URL.
            server.root_url = "https://${cluster.methods.mkAppHostname "grafana"}";
            security.disable_gravatar = "true";
            # Anonymous usage stats go to stats.grafana.org, which the network policy denies.
            analytics.reporting_enabled = "false";
            "log.console".format = "json";
          };

          # Grafana's image installs these plugins on startup.
          deployment.spec.template.spec.containers = [
            {
              name = "grafana";
              env = [
                {
                  name = "GF_INSTALL_PLUGINS";
                  value = "victoriametrics-metrics-datasource,victoriametrics-logs-datasource";
                }
              ];
              resources = {
                requests = {
                  cpu = "50m";
                  memory = "640Mi";
                };
                limits.memory = "768Mi";
              };
            }
          ];

          # The operator merges these over its own: grafana-data replaces its emptyDir.
          deployment.spec = {
            strategy.type = "Recreate";
            template.spec = {
              securityContext = {
                fsGroup = uid;
                fsGroupChangePolicy = "OnRootMismatch";
              };
              volumes = [
                {
                  name = "grafana-data";
                  persistentVolumeClaim.claimName = "grafana";
                }
              ];
            };
          };

          httpRoute.spec = {
            parentRefs = [
              {
                group = "gateway.networking.k8s.io";
                kind = "Gateway";
                name = "apps";
                namespace = "envoy-gateway-system";
                sectionName = "https";
              }
            ];
            hostnames = [ (cluster.methods.mkAppHostname "grafana") ];
          };
        };
      };
    };
}
