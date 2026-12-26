# node-exporter on every node: job node-exporter for the upstream rules and
# dashboards, and the disks' power mode (services/k3s/disk-power-mode.nix).
_: {
  den.aspects.kubernetes.monitoring.node-exporter.firewall-ports = _: [
    {
      port = 9100;
      protocol = "TCP";
      description = "node-exporter";
      from = [ "cluster" ];
    }
  ];

  den.aspects.kubernetes.monitoring.node-exporter.k8s-manifests =
    { charts, ... }:
    let
      # The k8s-stack's release name, kept: it's in the immutable selectors.
      release = "victoria-metrics";
    in
    {
      # The host's network, PIDs and root filesystem.
      podSecurity.namespaces.monitoring = "privileged";

      applications.node-exporter = {
        namespace = "monitoring";
        flux.dependsOn = [ "victoria-metrics-operator" ];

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

        resources.vmServiceScrapes."${release}-prometheus-node-exporter".spec = {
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
    };
}
