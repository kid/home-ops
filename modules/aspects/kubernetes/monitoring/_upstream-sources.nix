# Upstream repositories the stack's alerting rules and Grafana dashboards come
# from (victoria-metrics/_rules.nix, grafana-operator/_upstream-dashboards.nix),
# pinned by release and checked out to only the files they read. VictoriaMetrics'
# and VictoriaLogs' releases also set the operator's component versions.
{ fetchFromGitHub }:
{
  kubePrometheus = fetchFromGitHub {
    owner = "prometheus-operator";
    repo = "kube-prometheus";
    # renovate: datasource=github-releases depName=prometheus-operator/kube-prometheus
    rev = "v0.19.0";
    hash = "sha256-8afBrTtHvnBkOmP267WCML4qoea95AGVSjX+k403o5M=";
    nonConeMode = true;
    sparseCheckout = [
      "/manifests/alertmanager-prometheusRule.yaml"
      "/manifests/kubeStateMetrics-prometheusRule.yaml"
      "/manifests/kubePrometheus-prometheusRule.yaml"
      "/manifests/kubernetesControlPlane-prometheusRule.yaml"
      "/manifests/nodeExporter-prometheusRule.yaml"
      "/manifests/grafana-dashboardDefinitions.yaml"
    ];
  };

  victoriaMetrics = fetchFromGitHub {
    owner = "VictoriaMetrics";
    repo = "VictoriaMetrics";
    # renovate: datasource=github-releases depName=VictoriaMetrics/VictoriaMetrics
    rev = "v1.159.0";
    hash = "sha256-5tdo+XvVzZNAjtnR+JWU81jZoVdjQZ4MwqPoQbDj998=";
    nonConeMode = true;
    sparseCheckout = [
      "/deployment/docker/rules/alerts-health.yml"
      "/deployment/docker/rules/alerts-single-node.yml"
      "/deployment/docker/rules/alerts-vmagent.yml"
      "/deployment/docker/rules/alerts-vmalert.yml"
      "/dashboards/operator.json"
      "/dashboards/victoriametrics.json"
      "/dashboards/vmagent.json"
      "/dashboards/vmalert.json"
    ];
  };

  victoriaLogs = fetchFromGitHub {
    owner = "VictoriaMetrics";
    repo = "VictoriaLogs";
    # renovate: datasource=github-releases depName=VictoriaMetrics/VictoriaLogs
    rev = "v1.56.0";
    hash = "sha256-nxLogWmMBzJ34TS9UguDHQz7ATbAeq/kMHkfOuxBhZM=";
    nonConeMode = true;
    sparseCheckout = [
      "/deployment/docker/rules/alerts-vlogs.yml"
      "/deployment/docker/rules/alerts-health.yml"
      "/dashboards/victorialogs.json"
    ];
  };

  # The operator chart's appVersion.
  operator = fetchFromGitHub {
    owner = "VictoriaMetrics";
    repo = "operator";
    # renovate: datasource=github-releases depName=VictoriaMetrics/operator
    rev = "v0.76.0";
    hash = "sha256-EWLF5CPPkA7nh+2kEWJmuZ1TKRqrQwC+R3dh73TwFbQ=";
    nonConeMode = true;
    sparseCheckout = [ "/config/alerting/vmoperator-rules.yaml" ];
  };

  kubernetesDashboards = fetchFromGitHub {
    owner = "dotdc";
    repo = "grafana-dashboards-kubernetes";
    # renovate: datasource=github-releases depName=dotdc/grafana-dashboards-kubernetes
    rev = "v3.4.0";
    hash = "sha256-JdhxHsm0YOn563mtZYU/ssaYWmlvV8av+Sy8B9G41K8=";
    nonConeMode = true;
    sparseCheckout = [
      "/dashboards/k8s-system-api-server.json"
      "/dashboards/k8s-views-global.json"
      "/dashboards/k8s-views-namespaces.json"
      "/dashboards/k8s-views-nodes.json"
      "/dashboards/k8s-views-pods.json"
    ];
  };

  # No releases: bumped by hand.
  nodeExporterDashboards = fetchFromGitHub {
    owner = "rfmoz";
    repo = "grafana-dashboards";
    rev = "379822b9c49a10a3d42c3eec5ed8e6b24271c7bc";
    hash = "sha256-TqYKJkkeUK/yzpXZkQxbaZCI/+SBl8qwtacbQFe5bbs=";
    nonConeMode = true;
    sparseCheckout = [ "/prometheus/node-exporter-full.json" ];
  };
}
