# Ships the host's journal to VictoriaLogs: an OTel collector reads it with
# the host's own journalctl, maps it to the names the pod and syslog logs use
# (host.name, service.name, severity) and sends OTLP to the cluster's
# victoria-metrics-hosts endpoint (kubernetes/victoria-metrics/hosts.nix):
# VLSingle's ClusterIP from a k3s node, its insert-only VMAuth from the others.
# The journal cursor and the export queue are kept in the state directory,
# so a reboot or a stretch offline (fw13) resumes instead of losing entries.
{ config, den, ... }:
let
  # The module's DynamicUser keeps it in /var/lib/private/opentelemetry-collector.
  stateDir = "/var/lib/opentelemetry-collector";

  # journald PRIORITY → OTel severity; emerg/alert/crit are FATAL.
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
    # All of /var/lib/private, which systemd requires at 0700: impermanence
    # gives the directories it creates the mode of their /persist copy, so
    # persisting only the collector's would leave the parent at 0755. The
    # mode applies when the /persist copy is created.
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
        isNode = host.hasAspect den.aspects.k3s.node-base;
        receiving =
          config.den.clusters
          |> lib.filterAttrs (_: c: c.includesAspect den.aspects.kubernetes.victoria-metrics-hosts);
        cluster =
          if isNode then
            config.den.clusters.${host.settings.k3s.clusterName}
          else if lib.length (lib.attrNames receiving) == 1 then
            lib.head (lib.attrValues receiving)
          else
            throw "den.aspects.system.logs on ${host.name}: needs exactly one cluster including kubernetes.victoria-metrics-hosts";
        endpoint =
          if isNode then
            "http://${cluster.networks.services.assignments.vlsingle-hosts}:9428"
          else
            "http://${cluster.networks.loadBalancer.assignments.logs}:8427";

        statements = [
          ''merge_maps(log.cache, log.body, "upsert") where IsMap(log.body)''
          ''set(log.body, log.cache["MESSAGE"])''
          ''set(log.attributes["host.name"], log.cache["_HOSTNAME"])''
          ''set(log.attributes["service.name"], log.cache["SYSLOG_IDENTIFIER"])''
          ''set(log.attributes["service.name"], log.cache["_COMM"]) where log.attributes["service.name"] == nil''
          ''set(log.attributes["systemd.unit"], log.cache["_SYSTEMD_UNIT"])''
          ''set(log.attributes["process.pid"], Int(log.cache["_PID"])) where log.cache["_PID"] != nil''
          ''set(log.attributes["process.executable.name"], log.cache["_COMM"])''
          ''set(log.attributes["journald.transport"], log.cache["_TRANSPORT"])''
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
      lib.mkIf (cluster.includesAspect den.aspects.kubernetes.victoria-metrics-hosts) {
        services.opentelemetry-collector = {
          enable = true;
          package = pkgs.opentelemetry-collector-contrib;
          settings = {
            # StateDirectory makes it at runtime; create_directory skips the
            # existence check `otelcol validate` runs in the build sandbox.
            extensions.file_storage = {
              directory = stateDir;
              create_directory = true;
            };

            receivers.journald = {
              # Only new entries the first time; the cursor after that.
              start_at = "end";
              journalctl_path = "${pkgs.systemd}/bin/journalctl";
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
              batch = { };
            };

            exporters."otlphttp/victorialogs" = {
              logs_endpoint = "${endpoint}/insert/opentelemetry/v1/logs";
              headers."VL-Stream-Fields" = "host.name,service.name";
              # Kept until VictoriaLogs is reachable again, however long: the
              # receiver's cursor only moves on while the queue has room.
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
                  "batch"
                ];
                exporters = [ "otlphttp/victorialogs" ];
              };
              # Its own logs go to the journal it reads.
              telemetry.logs.encoding = "json";
            };
          };
        };
      };
  };
}
