# Alerts on the hosts' kernel audit records (rules in system/logs.nix, shipped from the
# journal as service.name audit). LogsQL rules for the logs VMAlert (logs.nix); the group
# interval is each rule's window. Each record's fields are in its message, extracted here.
{ lib, ... }:
let
  rule =
    {
      alert,
      key,
      filter ? null,
      summary,
    }:
    {
      inherit alert;
      expr = lib.concatStringsSep " | " (
        [
          "service.name:=audit audit.type:SYSCALL ${key}"
          ''extract "auid=<auid> "''
          ''extract "comm=\"<comm>\""''
          ''extract "exe=\"<exe>\""''
          ''extract "key=\"<key>\""''
        ]
        ++ lib.optional (filter != null) "filter ${filter}"
        ++ [
          "rename host.name as host"
          "stats by (host, key, comm, exe, auid) count() as records"
        ]
      );
      labels.severity = "warning";
      annotations.summary = summary;
    };

  # auid 4294967295: no login session (a daemon, or the kernel).
  by = "{{ $labels.comm }} ({{ $labels.exe }}, login uid {{ $labels.auid }})";
in
{
  den.aspects.kubernetes.monitoring.victoria-metrics.host-audit.k8s-manifests = _: {
    applications.victoria-metrics.resources.vmRules.host-audit = {
      metadata.labels.vmalert = "logs";
      spec.groups = [
        {
          name = "host-audit";
          type = "vlogs";
          interval = "5m";
          # See cilium's policy-denied-flows: aligned timestamps trip vmsingle's cache offset.
          eval_alignment = false;
          rules = [
            (rule {
              # The kernel's own autoloads run modprobe outside any session, and so does
              # systemd-modules-load at boot.
              alert = "HostKernelModuleLoaded";
              key = ''"key=\"modules\""'';
              filter = ''-(comm:in(modprobe,"systemd-modules") auid:4294967295)'';
              summary = "{{ $labels.host }}: kernel module (un)loaded by ${by}";
            })
            (rule {
              alert = "HostPtrace";
              key = ''"key=\"ptrace\""'';
              summary = "{{ $labels.host }}: ptrace by ${by}";
            })
            (rule {
              alert = "HostExecFromTmp";
              key = ''"key=\"exec-tmp\""'';
              summary = "{{ $labels.host }}: {{ $labels.exe }} executed from a temporary directory, login uid {{ $labels.auid }}";
            })
            (rule {
              # NixOS activation rewrites these with perl scripts (update-users-groups, setup-etc).
              alert = "HostSensitiveFileChanged";
              key = ''("key=\"identity\"" OR "key=\"sudoers\"" OR "key=\"ssh\"")'';
              filter = ''-exe:~"/bin/perl$"'';
              summary = "{{ $labels.host }}: {{ $labels.key }} files changed by ${by}";
            })
          ];
        }
      ];
    };
  };
}
