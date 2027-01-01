# Prometheus metrics for the media apps via exportarr sidecars, and an alert
# for downloads stuck in Sonarr's or Radarr's queue.
{ den, lib, ... }:
let
  port = 9707;
  commands = {
    sonarr = "sonarr";
    animarr = "sonarr";
    sonarr-fr = "sonarr";
    radarr = "radarr";
    radarr-fr = "radarr";
    prowlarr = "prowlarr";
    sabnzbd = "sabnzbd";
  };
  stuckStates = "importBlocked|importPending|failedPending";
in
{
  den.aspects.kubernetes.media.exportarr.k8s-manifests =
    {
      cluster,
      config,
      images,
      pkgs,
      ...
    }:
    let
      src = pkgs.callPackage ./_source.nix { };
      apps = lib.filterAttrs (
        name: _: cluster.includesAspect den.aspects.kubernetes.media.${name}
      ) commands;
      names = lib.attrNames apps;
      sidecar =
        name: command:
        let
          apiKey = cluster.methods.mkMediaApiKey name;
          appPort =
            (lib.findFirst (
              p: p.name == "http"
            ) (throw "${name}: no http port") config.applications.${name}.resources.services.${name}.spec.ports)
            .port;
          probe.httpGet = {
            path = "/healthz";
            port = "metrics";
          };
        in
        {
          image = images.exportarr;
          args = [ command ];
          env = {
            PORT.value = toString port;
            URL.value = "http://localhost:${toString appPort}";
            API_KEY.valueFrom.secretKeyRef = {
              name = apiKey.item;
              key = apiKey.field;
            };
            LOG_FORMAT.value = "json";
            # Below the limit, so the GC keeps up with large responses.
            GOMEMLIMIT.value = "100MiB";
          };
          ports.metrics.containerPort = port;
          livenessProbe = probe;
          readinessProbe = probe;
          securityContext = {
            allowPrivilegeEscalation = false;
            readOnlyRootFilesystem = true;
            capabilities.drop = [ "ALL" ];
          };
          resources = {
            requests = {
              cpu = "10m";
              memory = "32Mi";
            };
            limits.memory = "128Mi";
          };
        };
      appLabel = "app.kubernetes.io/name";
      podLabel = "__meta_kubernetes_pod_label_app_kubernetes_io_name";
    in
    {
      applications =
        lib.mapAttrs (name: command: {
          resources.deployments.${name}.spec.template.spec.containers.exportarr = sidecar name command;
        }) apps
        // {
          exportarr = {
            namespace = "media";
            flux.dependsOn = [
              "victoria-metrics"
              "grafana-operator"
            ];

            resources = {
              # Each app's own policy doesn't admit vmagent.
              ciliumNetworkPolicies.exportarr-scrape.spec = {
                endpointSelector.matchExpressions = [
                  {
                    key = appLabel;
                    operator = "In";
                    values = names;
                  }
                ];
                ingress = [ (cluster.methods.netpol.scrapeIngress [ port ]) ];
              };

              # The dashboards select by job and instance.
              vmPodScrapes.exportarr.spec = {
                selector.matchExpressions = [
                  {
                    key = appLabel;
                    operator = "In";
                    values = names;
                  }
                ];
                podMetricsEndpoints = [
                  {
                    port = "metrics";
                    interval = "2m";
                    scrapeTimeout = "90s";
                    relabelConfigs =
                      map
                        (targetLabel: {
                          sourceLabels = [ podLabel ];
                          inherit targetLabel;
                        })
                        [
                          "job"
                          "instance"
                        ];
                  }
                ];
              };

              grafanaDashboards = {
                # Its datasource variable picks the Prometheus-typed datasource.
                exportarr-media.spec = {
                  instanceSelector.matchLabels.dashboards = "grafana";
                  allowCrossNamespaceImport = true;
                  json = builtins.readFile "${src}/examples/grafana/dashboard2.json";
                };
                exportarr-radarr.spec = {
                  instanceSelector.matchLabels.dashboards = "grafana";
                  allowCrossNamespaceImport = true;
                  json = builtins.readFile "${src}/examples/grafana/dashboard.json";
                  datasources = [
                    {
                      inputName = "DS_PROMETHEUS";
                      datasourceName = "Prometheus";
                    }
                  ];
                };
              };

              vmRules.exportarr.spec.groups = [
                {
                  name = "exportarr";
                  rules = [
                    {
                      alert = "ArrDownloadStuck";
                      # A warning or error on the download counts whatever its state.
                      expr = ''
                        sum by (instance) (
                          {__name__=~"(sonarr|radarr)_queue_total", download_state=~"${stuckStates}"}
                          or {__name__=~"(sonarr|radarr)_queue_total", download_status=~"warning|error"}
                        ) > 0
                      '';
                      # importPending lasts while an import runs.
                      for = "1h";
                      labels.severity = "warning";
                      annotations.summary = "{{ $labels.instance }} has had {{ $value }} download(s) stuck in its queue for an hour";
                    }
                  ];
                }
              ];
            };
          };
        };
    };
}
