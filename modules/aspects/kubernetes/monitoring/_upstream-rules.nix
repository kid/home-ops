# The upstream alerting rules, read at build time from the pins in
# _upstream-sources.nix: a VMRule per rule file, by application. Local changes are the
# overrides below, each checked against the upstream text it replaces.
{ lib, sources }:
let
  inherit (sources)
    kubePrometheus
    victoriaMetrics
    victoriaLogs
    operator
    ;

  vmRules = "${victoriaMetrics}/deployment/docker/rules";
  vlRules = "${victoriaLogs}/deployment/docker/rules";

  # By application: a PrometheusRule or VMRule (spec.groups), or a plain rule file (groups).
  ruleFiles = {
    victoria-metrics = {
      kube-prometheus-alertmanager = "${kubePrometheus}/manifests/alertmanager-prometheusRule.yaml";
      kube-prometheus-kube-state-metrics = "${kubePrometheus}/manifests/kubeStateMetrics-prometheusRule.yaml";
      kube-prometheus-general = "${kubePrometheus}/manifests/kubePrometheus-prometheusRule.yaml";
      kube-prometheus-control-plane = "${kubePrometheus}/manifests/kubernetesControlPlane-prometheusRule.yaml";
      kube-prometheus-node-exporter = "${kubePrometheus}/manifests/nodeExporter-prometheusRule.yaml";
      victoriametrics-health = "${vmRules}/alerts-health.yml";
      victoriametrics-single-node = "${vmRules}/alerts-single-node.yml";
      victoriametrics-vmagent = "${vmRules}/alerts-vmagent.yml";
      victoriametrics-vmalert = "${vmRules}/alerts-vmalert.yml";
      victoriametrics-operator = "${operator}/config/alerting/vmoperator-rules.yaml";
    };
    victoria-logs = {
      victorialogs = "${vlRules}/alerts-vlogs.yml";
      victorialogs-health = "${vlRules}/alerts-health.yml";
    };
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
in
# Each application's VMRules, as a module of it.
lib.mapAttrs (_: files: {
  resources.vmRules = lib.mapAttrs (_: file: { spec.groups = groupsOf file; }) files;
}) ruleFiles
