# Ships the host's journal to VictoriaLogs through an OTel collector.
{ config, den, ... }:
let
  # DynamicUser keeps it in /var/lib/private/opentelemetry-collector.
  stateDir = "/var/lib/opentelemetry-collector";

  priorities = {
    "0" = "FATAL";
    "1" = "FATAL";
    "2" = "FATAL";
    "3" = "ERROR";
    "4" = "WARN";
    "5" = "INFO2";
    "6" = "INFO";
    "7" = "DEBUG";
  };
  severityTexts = [
    "DEBUG"
    "INFO"
    "WARN"
    "ERROR"
    "FATAL"
  ];
in
{
  den.aspects.system.logs = {
    # All of /var/lib/private: systemd requires it at 0700, and impermanence
    # copies the mode of the /persist copy.
    persist.directories = [
      {
        directory = "/var/lib/private";
        mode = "0700";
      }
    ];

    nixos =
      {
        host,
        lib,
        pkgs,
        ...
      }:
      let
        isNode = host.hasAspect den.aspects.services.k3s.node-base;
        receiving =
          config.den.clusters
          |> lib.filterAttrs (
            _: c: c.includesAspect den.aspects.kubernetes.monitoring.victoria-metrics.hosts
          );
        cluster =
          if isNode then
            config.den.clusters.${host.settings.services.k3s.clusterName}
          else if lib.length (lib.attrNames receiving) == 1 then
            lib.head (lib.attrValues receiving)
          else
            throw "den.aspects.system.logs on ${host.name}: needs exactly one cluster including kubernetes.victoria-metrics-hosts";
        endpoint =
          if isNode then
            "http://${cluster.networks.services.assignments.vlsingle-hosts}:9428"
          else
            "http://${cluster.networks.loadBalancer.assignments.logs}:8427";

        # Kernel audit records for intrusion detection, read by journald's audit socket (no
        # auditd) and shipped with the rest of the journal. Both ABIs: a 32-bit syscall
        # skips a b64-only rule. Workstations skip the rules their nix builds and desktop
        # apps would flood: exec from /tmp, ptrace, and every command of a login session.
        # The receiver always passes `--priority`, and audit records carry no PRIORITY, so
        # they never matched. `--priority` can't be OR-ed with a match: spell its levels out
        # (info and up, the receiver's default) and add the audit transport.
        journalctl = pkgs.writeShellScript "journalctl-with-audit" ''
          args=()
          while [ $# -gt 0 ]; do
            if [ "$1" = --priority ]; then
              shift 2
              continue
            fi
            args+=("$1")
            shift
          done
          exec ${pkgs.systemd}/bin/journalctl "''${args[@]}" \
            PRIORITY=0 PRIORITY=1 PRIORITY=2 PRIORITY=3 PRIORITY=4 PRIORITY=5 PRIORITY=6 \
            + _TRANSPORT=audit
        '';

        bothArches =
          rule:
          map (arch: "-a always,exit -F arch=${arch} ${rule}") [
            "b64"
            "b32"
          ];
        auditRules = [
          # Every BPF program load (Cilium regenerates its endpoints' all day) and systemd's
          # unit starts and stops, which the journal already has.
          "-a always,exclude -F msgtype=BPF"
          "-a always,exclude -F msgtype=SERVICE_START"
          "-a always,exclude -F msgtype=SERVICE_STOP"
        ]
        ++ bothArches "-S init_module,finit_module,delete_module -k modules"
        ++ [
          "-w /etc/passwd -p wa -k identity"
          "-w /etc/shadow -p wa -k identity"
          "-w /etc/group -p wa -k identity"
          "-w /etc/sudoers -p wa -k sudoers"
          # Writes only: impermanence's activation resets /etc/ssh's owner and mode from
          # /persist (chown/chmod --reference) on every switch. Keys and config are writes.
          "-w /etc/ssh -p w -k ssh"
        ]
        ++ lib.optionals isNode (
          bothArches "-S ptrace -k ptrace"
          ++ bothArches "-S execve -F auid>=1000 -F auid!=unset -k user-exec"
          ++ [
            "-w /tmp -p x -k exec-tmp"
            "-w /var/tmp -p x -k exec-tmp"
            "-w /dev/shm -p x -k exec-tmp"
          ]
        );

        statements = [
          ''merge_maps(log.cache, log.body, "upsert") where IsMap(log.body)''
          ''set(log.body, log.cache["MESSAGE"])''
          ''set(log.attributes["host.name"], log.cache["_HOSTNAME"])''
          ''set(log.attributes["service.name"], log.cache["SYSLOG_IDENTIFIER"])''
          ''set(log.attributes["service.name"], log.cache["_COMM"]) where log.attributes["service.name"] == nil''
          # Kernel audit records (SYSLOG_IDENTIFIER audit): the record's fields stay in the body.
          ''set(log.attributes["audit.type"], log.cache["_AUDIT_TYPE_NAME"]) where log.cache["_TRANSPORT"] == "audit"''
          ''set(log.attributes["audit.id"], log.cache["_AUDIT_ID"]) where log.cache["_TRANSPORT"] == "audit"''
          ''set(log.attributes["systemd.unit"], log.cache["_SYSTEMD_UNIT"])''
          ''set(log.attributes["process.pid"], Int(log.cache["_PID"])) where log.cache["_PID"] != nil''
          ''set(log.attributes["process.executable.name"], log.cache["_COMM"])''
          ''set(log.attributes["journald.transport"], log.cache["_TRANSPORT"])''
          # The API server's audit events (k3s server.nix): fields, their own stream, a short body.
          ''merge_maps(log.attributes, ParseJSON(log.body), "upsert") where log.attributes["service.name"] == "k3s" and IsMatch(log.body, "^\\{\"kind\":\"Event\"")''
          ''set(log.attributes["service.name"], "kube-apiserver-audit") where log.attributes["service.name"] == "k3s" and log.attributes["auditID"] != nil''
          ''set(log.body, Concat([log.attributes["verb"], log.attributes["requestURI"], log.attributes["user"]["username"]], " ")) where log.attributes["service.name"] == "kube-apiserver-audit"''
        ]
        ++ lib.mapAttrsToList (
          priority: severity:
          ''set(log.severity_number, SEVERITY_NUMBER_${severity}) where log.cache["PRIORITY"] == "${priority}"''
        ) priorities
        ++ lib.imap0 (
          i: text:
          let
            upper = lib.elemAt severityTexts (i + 1);
          in
          ''set(log.severity_text, "${text}") where log.severity_number >= SEVERITY_NUMBER_${text}''
          + lib.optionalString (
            i + 1 < lib.length severityTexts
          ) " and log.severity_number < SEVERITY_NUMBER_${upper}"
        ) severityTexts;
      in
      lib.mkIf (cluster.includesAspect den.aspects.kubernetes.monitoring.victoria-metrics.hosts) {
        security.audit = {
          enable = true;
          rules = auditRules;
        };

        services.opentelemetry-collector = {
          enable = true;
          package = pkgs.opentelemetry-collector-contrib;
          settings = {
            # create_directory skips the existence check `otelcol validate` runs in the sandbox.
            extensions.file_storage = {
              directory = stateDir;
              create_directory = true;
            };

            receivers.journald = {
              start_at = "end";
              journalctl_path = journalctl;
              convert_message_bytes = true;
              storage = "file_storage";
            };

            processors = {
              "transform/journal" = {
                error_mode = "ignore";
                log_statements = [
                  {
                    context = "log";
                    inherit statements;
                  }
                ];
              };
              # With no audit daemon registered the kernel also printks each record, rate-limited;
              # the audit transport above already has them all.
              "filter/audit-printk".logs.log_record = [
                ''attributes["service.name"] == "kernel" and IsString(body) and IsMatch(body, "^audit: type=")''
              ];
              batch = { };
            };

            exporters."otlphttp/victorialogs" = {
              logs_endpoint = "${endpoint}/insert/opentelemetry/v1/logs";
              headers."VL-Stream-Fields" = "host.name,service.name";
              # The receiver's cursor only moves on while the queue has room.
              sending_queue = {
                storage = "file_storage";
                block_on_overflow = true;
              };
              retry_on_failure.max_elapsed_time = 0;
            };

            service = {
              extensions = [ "file_storage" ];
              pipelines.logs = {
                receivers = [ "journald" ];
                processors = [
                  "transform/journal"
                  "filter/audit-printk"
                  "batch"
                ];
                exporters = [ "otlphttp/victorialogs" ];
              };
              telemetry.logs.encoding = "json";
            };
          };
        };
      };
  };
}
