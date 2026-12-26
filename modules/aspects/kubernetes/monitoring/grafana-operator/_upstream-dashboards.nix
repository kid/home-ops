# The upstream Grafana dashboards, read at build time from the pins in
# ../_upstream-sources.nix: a GrafanaDashboard each.
{ lib, sources }:
let
  inherit (sources)
    kubePrometheus
    victoriaMetrics
    victoriaLogs
    kubernetesDashboards
    nodeExporterDashboards
    ;

  kubePrometheusDashboards =
    (lib.kube.fromYAMLFile "${kubePrometheus}/manifests/grafana-dashboardDefinitions.yaml" |> lib.head)
    .items
    |> map (
      configMap:
      lib.nameValuePair (lib.removePrefix "grafana-dashboard-" configMap.metadata.name) (
        configMap.data |> lib.attrValues |> lib.head
      )
    )
    |> lib.listToAttrs;

  dashboards = {
    inherit (kubePrometheusDashboards)
      alertmanager-overview
      cluster-total
      controller-manager
      grafana-overview
      kubelet
      namespace-by-pod
      namespace-by-workload
      pod-total
      scheduler
      workload-total
      ;
    node-exporter-full = builtins.readFile "${nodeExporterDashboards}/prometheus/node-exporter-full.json";
    victoriametrics-operator = builtins.readFile "${victoriaMetrics}/dashboards/operator.json";
    victoriametrics-single-node = builtins.readFile "${victoriaMetrics}/dashboards/victoriametrics.json";
    victoriametrics-vmagent = builtins.readFile "${victoriaMetrics}/dashboards/vmagent.json";
    victoriametrics-vmalert = builtins.readFile "${victoriaMetrics}/dashboards/vmalert.json";
  }
  // (
    [
      "system-api-server"
      "views-global"
      "views-namespaces"
      "views-nodes"
      "views-pods"
    ]
    |> map (
      name:
      lib.nameValuePair "kubernetes-${name}" (
        builtins.readFile "${kubernetesDashboards}/dashboards/k8s-${name}.json"
      )
    )
    |> lib.listToAttrs
  );

  # One cluster, no `cluster` label: a hidden empty constant makes the
  # dashboards' cluster="$cluster" matchers match the absent label.
  withoutClusterVariable =
    json:
    let
      dashboard = builtins.fromJSON json;
      clusterConstant = {
        name = "cluster";
        type = "constant";
        query = "";
        hide = 2;
      };
    in
    dashboard
    // lib.optionalAttrs (dashboard ? templating) {
      templating = dashboard.templating // {
        list = map (v: if v.name == "cluster" then clusterConstant else v) dashboard.templating.list;
      };
    }
    |> builtins.toJSON;
in
# Each application's dashboards, as a module of grafana-operator.
lib.mapAttrs
  (_: dashboards: {
    resources.grafanaDashboards = lib.mapAttrs (_: json: {
      spec = {
        instanceSelector.matchLabels.dashboards = "grafana";
        json = withoutClusterVariable json;
      };
    }) dashboards;
  })
  {
    victoria-metrics = dashboards;
    victoria-logs.victorialogs = builtins.readFile "${victoriaLogs}/dashboards/victorialogs.json";
  }
