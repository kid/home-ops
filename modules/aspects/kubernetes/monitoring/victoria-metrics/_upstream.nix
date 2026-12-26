# The upstream alerting rules and Grafana dashboards, read at build time from
# the pins in _sources.nix: a VMRule per rule file, a GrafanaDashboard per
# dashboard. Local changes are the overrides below, each checked against the
# upstream text it replaces.
{ lib, sources }:
let
  inherit (sources)
    kubePrometheus
    victoriaMetrics
    victoriaLogs
    operator
    kubernetesDashboards
    nodeExporterDashboards
    ;

  vmRules = "${victoriaMetrics}/deployment/docker/rules";
  vlRules = "${victoriaLogs}/deployment/docker/rules";

  # A PrometheusRule or VMRule (spec.groups), or a plain rule file (groups).
  ruleFiles = {
    kube-prometheus-alertmanager = "${kubePrometheus}/manifests/alertmanager-prometheusRule.yaml";
    kube-prometheus-kube-state-metrics = "${kubePrometheus}/manifests/kubeStateMetrics-prometheusRule.yaml";
    kube-prometheus-general = "${kubePrometheus}/manifests/kubePrometheus-prometheusRule.yaml";
    kube-prometheus-control-plane = "${kubePrometheus}/manifests/kubernetesControlPlane-prometheusRule.yaml";
    kube-prometheus-node-exporter = "${kubePrometheus}/manifests/nodeExporter-prometheusRule.yaml";
    victoriametrics-health = "${vmRules}/alerts-health.yml";
    victoriametrics-single-node = "${vmRules}/alerts-single-node.yml";
    victoriametrics-vmagent = "${vmRules}/alerts-vmagent.yml";
    victoriametrics-vmalert = "${vmRules}/alerts-vmalert.yml";
    victorialogs = "${vlRules}/alerts-vlogs.yml";
    victorialogs-health = "${vlRules}/alerts-health.yml";
    victoriametrics-operator = "${operator}/config/alerting/vmoperator-rules.yaml";
  };

  # Empty by design here: no container sets a CPU limit, and count:up0 is empty
  # while every target is up.
  disabledGroups = [
    "k8s.rules.container_cpu_limits"
    "kube-prometheus-general.rules"
  ];

  exprOverrides = {
    # The scheduler quantiles are NaN (dropped) unless a pod was scheduled in the last 5m.
    vmalert.RecordingRulesNoData = {
      from = "sum(vmalert_recording_rules_last_evaluation_samples) without(id) < 1";
      to = ''sum(vmalert_recording_rules_last_evaluation_samples{group!="kube-scheduler.rules"}) without(id) < 1'';
    };
  };

  # kube-prometheus' Alertmanager job, as the operator scrapes the VMAlertmanager.
  alertmanagerJob = {
    from = ''job="alertmanager-main"'';
    to = ''job="vmalertmanager-victoria-metrics"'';
  };

  ruleName = rule: rule.alert or rule.record;

  overrideRule =
    group: rule:
    let
      override = exprOverrides.${group}.${ruleName rule} or null;
    in
    if override == null then
      rule
    else
      assert lib.assertMsg (
        rule.expr == override.from
      ) "${group}/${ruleName rule}: the upstream expr changed, review its override";
      rule // { expr = override.to; };

  overrideGroup =
    group:
    let
      rules = map (overrideRule group.name) group.rules;
    in
    if group.name == "alertmanager.rules" then
      assert lib.assertMsg (lib.any (
        r: lib.hasInfix alertmanagerJob.from r.expr
      ) rules) "alertmanager.rules: no rule selects ${alertmanagerJob.from} anymore";
      group
      // {
        rules = map (
          r: r // { expr = builtins.replaceStrings [ alertmanagerJob.from ] [ alertmanagerJob.to ] r.expr; }
        ) rules;
      }
    else
      group // { inherit rules; };

  groupsOf =
    file:
    lib.kube.fromYAMLFile file
    |> lib.concatMap (doc: doc.spec.groups or doc.groups)
    |> lib.filter (g: !lib.elem g.name disabledGroups)
    |> map overrideGroup;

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
    victorialogs = builtins.readFile "${victoriaLogs}/dashboards/victorialogs.json";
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
{
  resources.vmRules = lib.mapAttrs (_: file: { spec.groups = groupsOf file; }) ruleFiles;

  resources.grafanaDashboards = lib.mapAttrs (_: json: {
    spec = {
      instanceSelector.matchLabels.dashboards = "grafana";
      json = withoutClusterVariable json;
    };
  }) dashboards;
}
