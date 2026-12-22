# Falco: runtime intrusion detection on every node, from the kernel's syscalls (modern
# eBPF probe) against the stock rules. It only detects; its JSON alerts go through the
# OTel collector to VictoriaLogs, and the logs VMAlert raises them.
{ den, ... }:
let
  namespace = "falco";
  release = "falco";
  webPort = 8765;
  podLabels = {
    "app.kubernetes.io/name" = "falco";
    "app.kubernetes.io/instance" = release;
  };
  # The nodes' system containerd (services.k3s.containerd), for the container and pod names on each alert.
  containerdSocket = "/run/containerd/containerd.sock";
in
{
  den.aspects.kubernetes.falco.k8s-manifests =
    {
      charts,
      cluster,
      lib,
      ...
    }:
    {
      # Host /proc, /etc, /dev and the containerd socket are hostPath mounts.
      podSecurity.namespaces.${namespace} = "privileged";

      applications.victoria-metrics.resources.vmRules.falco =
        lib.mkIf (cluster.includesAspect den.aspects.kubernetes.victoria-metrics.logs)
          {
            metadata.labels.vmalert = "logs";
            spec.groups = [
              {
                name = "falco";
                type = "vlogs";
                interval = "5m";
                # See cilium's policy-denied-flows: aligned timestamps trip vmsingle's cache offset.
                eval_alignment = false;
                rules = [
                  {
                    # Notice and below (e.g. a shell in a container) stay in the logs only;
                    # kubectl exec already alerts from the k8s audit log.
                    alert = "FalcoAlert";
                    expr = lib.concatStringsSep " | " [
                      "k8s.namespace.name:=${namespace} k8s.container.name:=falco priority:in(Emergency,Alert,Critical,Error,Warning)"
                      "rename hostname as host, output_fields.k8s.ns.name as pod_namespace, output_fields.k8s.pod.name as pod, output_fields.proc.exepath as exe"
                      "stats by (rule, priority, host, pod_namespace, pod, exe) count() as events"
                    ];
                    labels.severity = "warning";
                    annotations.summary = "{{ $labels.host }}: {{ $labels.rule }} ({{ $labels.priority }}) in {{ $labels.pod_namespace }}/{{ $labels.pod }}, {{ $labels.exe }}, {{ $value }} events in 5m";
                  }
                ];
              }
            ];
          };

      applications.falco = {
        inherit namespace;

        helm.releases.${release} = {
          chart = charts.falcosecurity.falco;
          values = {
            driver = {
              kind = "modern_ebpf";
              # Capabilities (BPF, PERFMON, SYS_RESOURCE, SYS_PTRACE) instead of a privileged container.
              modernEbpf.leastPrivileged = true;
              # Only the kmod driver needs building or downloading.
              loader.enabled = false;
            };

            collectors.containerEngine.engines = {
              docker.enabled = false;
              podman.enabled = false;
              containerd.enabled = false;
              lxc.enabled = false;
              libvirt_lxc.enabled = false;
              bpm.enabled = false;
              cri.sockets = [ containerdSocket ];
            };

            # The init container installs the rules and the container plugin at pod start;
            # no sidecar swapping rules underneath a running Falco.
            falcoctl.artifact.follow.enabled = false;

            falco = {
              json_output = true;
              # Debug and Informational rules are telemetry, not detection.
              priority = "notice";
              # No syslog daemon in the container; stdout is collected.
              syslog_output.enabled = false;
              log_syslog = false;
            };

            # Event drops and per-rule counters, to tell a quiet Falco from a blind one.
            metrics = {
              enabled = true;
              interval = "1m";
            };
            serviceMonitor.create = true;

            resources = {
              requests = {
                cpu = "100m";
                memory = "256Mi";
              };
              limits.memory = "1Gi";
            };
          };
        };

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          falco = mkPolicy podLabels {
            ingress = [ (scrapeIngress [ webPort ]) ];
            # falcoctl's index, and the rules and container plugin from ghcr.io.
            egress = [
              (fqdnEgress
                [
                  "falcosecurity.github.io"
                  "ghcr.io"
                  "pkg-containers.githubusercontent.com"
                ]
                [ 443 ]
              )
            ];
          };
        };
      };
    };
}
