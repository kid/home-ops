# OTel Collector DaemonSet: ships every pod's log to VLSingle, mapped to OTel
# semantic conventions.
{ lib, ... }:
let
  # OTTL, run in order on every record. log.cache is per-record scratch state.
  transformStatements =
    let
      forKeys = keys: f: lib.concatMap f keys;
      messageKeys = [
        "msg"
        "message"
        "@m"
        "@mt"
      ];
      severities = [
        {
          regex = "^trace";
          number = "TRACE";
        }
        {
          regex = "^(debug|dbg|verb)";
          number = "DEBUG";
        }
        {
          regex = "^(info|notice)";
          number = "INFO";
        }
        {
          regex = "^warn";
          number = "WARN";
        }
        {
          regex = "^(err|eror)";
          number = "ERROR";
        }
        {
          regex = "^(fatal|crit|panic|dpanic|alert|emerg)";
          number = "FATAL";
        }
      ];
    in
    # JSON body → attributes.
    [
      ''set(log.cache["json"], true) where IsString(log.body) and IsMatch(log.body, "^\\s*\\{")''
      ''merge_maps(log.attributes, ParseJSON(log.body), "upsert") where log.cache["json"] == true''
    ]
    # Message → body.
    ++ forKeys messageKeys (k: [
      ''set(log.body, log.attributes["${k}"]) where log.cache["msg_key"] == nil and log.attributes["${k}"] != nil''
      ''set(log.cache["msg_key"], "${k}") where log.cache["msg_key"] == nil and log.attributes["${k}"] != nil''
    ])
    # Rust tracing (kaniop, kopiur) nests the message under fields.
    ++ [
      ''set(log.body, log.attributes["fields"]["message"]) where log.cache["msg_key"] == nil and IsMap(log.attributes["fields"]) and log.attributes["fields"]["message"] != nil''
      ''set(log.cache["msg_key"], "fields.message") where log.cache["msg_key"] == nil and IsMap(log.attributes["fields"]) and log.attributes["fields"]["message"] != nil''
      ''delete_key(log.attributes["fields"], "message") where log.cache["msg_key"] == "fields.message"''
      ''merge_maps(log.attributes, log.attributes["fields"], "insert") where IsMap(log.attributes["fields"])''
      ''delete_key(log.attributes, "fields") where IsMap(log.attributes["fields"])''
    ]
    ++ forKeys [ "msg" "message" "@m" ] (k: [
      ''delete_key(log.attributes, "${k}") where log.cache["msg_key"] == "${k}"''
    ])
    ++ [
      ''delete_key(log.attributes, "@mt")''
      # Recyclarr's JSON, beside its rendered message.
      ''delete_key(log.attributes, "message_template") where log.cache["json"] == true''

      # klog text (kube-state-metrics, …).
      ''merge_maps(log.cache, ExtractPatterns(log.body, "^(?P<klog_sev>[IWEF])\\d{4} [0-9:.]+ +\\d+ (?P<klog_file>[^ \\]]+):(?P<klog_line>\\d+)\\] (?P<klog_msg>[\\s\\S]*)$"), "upsert") where log.cache["json"] == nil and IsString(log.body)''
      ''set(log.body, log.cache["klog_msg"]) where log.cache["klog_msg"] != nil''
      ''set(log.attributes["code.file.path"], log.cache["klog_file"]) where log.cache["klog_file"] != nil''
      ''set(log.attributes["code.line.number"], Int(log.cache["klog_line"])) where log.cache["klog_line"] != nil''
      ''set(log.cache["lvl"], "info") where log.cache["klog_sev"] == "I"''
      ''set(log.cache["lvl"], "warn") where log.cache["klog_sev"] == "W"''
      ''set(log.cache["lvl"], "error") where log.cache["klog_sev"] == "E"''
      ''set(log.cache["lvl"], "fatal") where log.cache["klog_sev"] == "F"''

      # Rust tracing's default text format (atuin-server).
      ''merge_maps(log.cache, ExtractPatterns(log.body, "^\\d{4}-\\d\\d-\\d\\dT[0-9:.]+Z +(?P<tr_lvl>TRACE|DEBUG|INFO|WARN|ERROR) (?:(?P<tr_spans>(?:[\\w.]+(?:\\{[^}]*\\})?:)+) )?(?P<tr_target>\\w+(?:::\\w+)*): (?P<tr_rest>[\\s\\S]*)$"), "upsert") where log.cache["json"] == nil and IsString(log.body)''
      ''set(log.cache["lvl"], ToLowerCase(log.cache["tr_lvl"])) where log.cache["tr_lvl"] != nil''
      ''set(log.attributes["logger.name"], log.cache["tr_target"]) where log.cache["tr_target"] != nil''
      ''merge_maps(log.cache, ExtractPatterns(log.cache["tr_spans"], "^[\\w.]+\\{(?P<tr_span_kv>[^}]*)\\}"), "upsert") where log.cache["tr_spans"] != nil''
      ''merge_maps(log.attributes, ParseKeyValue(log.cache["tr_span_kv"], "=", " "), "upsert") where log.cache["tr_span_kv"] != nil and log.cache["tr_span_kv"] != ""''
      ''merge_maps(log.cache, ExtractPatterns(log.cache["tr_rest"], "^(?P<tr_msg>[\\s\\S]*?) ?(?P<tr_kv>(?:[\\w.]+=(?:\"[^\"]*\"|[^ \"]*)(?: |$))*)$"), "upsert") where log.cache["tr_rest"] != nil''
      ''merge_maps(log.attributes, ParseKeyValue(log.cache["tr_kv"], "=", " "), "upsert") where log.cache["tr_kv"] != nil and log.cache["tr_kv"] != ""''
      ''set(log.body, log.cache["tr_rest"]) where log.cache["tr_rest"] != nil''
      ''set(log.body, log.cache["tr_msg"]) where log.cache["tr_msg"] != nil and log.cache["tr_msg"] != ""''

      # Kanidm's tracing-forest trees, one record per request; severity is the tree's worst level.
      ''merge_maps(log.cache, ExtractPatterns(log.body, "^(?P<kanidm_id>[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}) (?P<kanidm_lvl>[A-Z]+) "), "upsert") where resource.attributes["k8s.container.name"] == "kanidm" and IsString(log.body)''
      ''set(log.cache["lvl"], ToLowerCase(log.cache["kanidm_lvl"])) where log.cache["kanidm_lvl"] != nil''
      ''set(log.cache["lvl"], "warn") where log.cache["kanidm_lvl"] != nil and log.cache["lvl"] != "error" and IsMatch(log.body, "(?m)^\\S+ WARN ")''
      ''set(log.cache["lvl"], "error") where log.cache["kanidm_lvl"] != nil and IsMatch(log.body, "(?m)^\\S+ ERROR ")''
      ''set(log.trace_id.string, Concat(Split(log.cache["kanidm_id"], "-"), "")) where log.cache["kanidm_id"] != nil and log.cache["kanidm_id"] != "00000000-0000-0000-0000-000000000000"''
      ''replace_pattern(log.body, "(?m)^[0-9a-f-]{36} [A-Z ]{8} ", "") where log.cache["kanidm_id"] != nil''

      # GitHub Actions runner trace (ARC runner pods).
      ''merge_maps(log.cache, ExtractPatterns(log.body, "^\\[(?:RUNNER|WORKER) \\d{4}-\\d\\d-\\d\\d [0-9:]+Z (?P<gh_lvl>[A-Z]+) +(?P<gh_src>[^\\]]+)\\] (?P<gh_msg>[\\s\\S]*)$"), "upsert") where log.cache["json"] == nil and IsString(log.body)''
      ''set(log.cache["lvl"], ToLowerCase(log.cache["gh_lvl"])) where log.cache["gh_lvl"] != nil''
      ''set(log.attributes["logger.name"], log.cache["gh_src"]) where log.cache["gh_src"] != nil''
      ''set(log.body, log.cache["gh_msg"]) where log.cache["gh_msg"] != nil''
      # Its console lines, "<ts>: <message>".
      ''replace_pattern(log.body, "^\\d{4}-\\d\\d-\\d\\d [0-9:]+Z: ", "") where resource.attributes["k8s.container.name"] == "runner" and log.cache["gh_msg"] == nil and IsString(log.body)''

      # Knot Resolver: "<ts> <process>[<pid>]: <rest>". The manager and supervisord prefix rest with
      # "[LEVL] ", the manager also with its logger; kresd's own lines carry only "[group] ", no level.
      ''merge_maps(log.cache, ExtractPatterns(log.body, "^\\d{4}-\\d\\d-\\d\\d [0-9:]+,\\d+ (?P<kr_proc>[\\w.-]+)\\[(?P<kr_pid>\\d+)\\](?: ?\\(stderr\\))?: (?P<kr_rest>[\\s\\S]*)$"), "upsert") where resource.attributes["k8s.container.name"] == "knot-resolver" and IsString(log.body)''
      ''merge_maps(log.cache, ExtractPatterns(log.cache["kr_rest"], "^\\[(?P<kr_lvl>[A-Z]{4})\\] (?P<kr_msg>[\\s\\S]*)$"), "upsert") where log.cache["kr_rest"] != nil''
      ''merge_maps(log.cache, ExtractPatterns(log.cache["kr_msg"], "^(?P<kr_logger>[\\w.]+): (?P<kr_text>[\\s\\S]*)$"), "upsert") where log.cache["kr_msg"] != nil and log.cache["kr_proc"] != "supervisor"''
      # kresd pads the group to 6 characters: "[io    ]".
      ''merge_maps(log.cache, ExtractPatterns(log.cache["kr_rest"], "^\\[(?P<kr_group>[a-z_]+) *\\] ?(?P<kr_text>[\\s\\S]*)$"), "upsert") where log.cache["kr_rest"] != nil and log.cache["kr_lvl"] == nil''
      ''set(log.attributes["process.title"], log.cache["kr_proc"]) where log.cache["kr_proc"] != nil''
      ''set(log.attributes["process.pid"], Int(log.cache["kr_pid"])) where log.cache["kr_pid"] != nil''
      ''set(log.attributes["logger.name"], log.cache["kr_logger"]) where log.cache["kr_logger"] != nil''
      ''set(log.attributes["logger.name"], Concat(["kresd", log.cache["kr_group"]], ".")) where log.cache["kr_group"] != nil''
      ''set(log.body, log.cache["kr_rest"]) where log.cache["kr_rest"] != nil''
      ''set(log.body, log.cache["kr_msg"]) where log.cache["kr_msg"] != nil''
      ''set(log.body, log.cache["kr_text"]) where log.cache["kr_text"] != nil''
      ''set(log.cache["lvl"], ToLowerCase(log.cache["kr_lvl"])) where log.cache["kr_lvl"] != nil''
      ''set(log.cache["lvl"], "notice") where log.cache["kr_lvl"] != nil and log.cache["lvl"] == "noti"''
      ''set(log.cache["lvl"], "debug") where log.cache["kr_lvl"] != nil and log.cache["lvl"] == "debg"''
      ''set(log.cache["lvl"], "trace") where log.cache["kr_lvl"] != nil and (log.cache["lvl"] == "trac" or log.cache["lvl"] == "blat")''
      # supervisord logs its unauthenticated control socket as CRIT; it's the pod's own rundir.
      ''set(log.cache["lvl"], "info") where log.cache["kr_proc"] == "supervisor" and IsMatch(log.body, "^Server 'unix_http_server' running without any HTTP authentication checking")''

      # Falco's alerts: the rendered alert in output, the level in priority (kept: alerts query it).
      ''set(log.body, log.attributes["output"]) where resource.attributes["k8s.container.name"] == "falco" and IsString(log.attributes["output"])''
      ''delete_key(log.attributes, "output") where resource.attributes["k8s.container.name"] == "falco" and IsString(log.attributes["output"])''
      ''set(log.cache["lvl"], ToLowerCase(log.attributes["priority"])) where resource.attributes["k8s.container.name"] == "falco" and IsString(log.attributes["priority"])''

      # Level → cache["lvl"], lower case. klog JSON has none: derived from v/err.
      ''set(log.cache["lvl"], ToLowerCase(log.attributes["level"])) where log.cache["lvl"] == nil and IsString(log.attributes["level"])''
      ''delete_key(log.attributes, "level") where IsString(log.attributes["level"])''
      ''set(log.cache["lvl"], ToLowerCase(log.attributes["@l"])) where log.cache["lvl"] == nil and IsString(log.attributes["@l"])''
      ''delete_key(log.attributes, "@l")''
      # zap with a "severity" level key (actions-runner-controller).
      ''set(log.cache["lvl"], ToLowerCase(log.attributes["severity"])) where log.cache["lvl"] == nil and log.cache["json"] == true and IsString(log.attributes["severity"])''
      ''delete_key(log.attributes, "severity") where IsString(log.attributes["severity"]) and log.cache["lvl"] == ToLowerCase(log.attributes["severity"])''
      ''set(log.cache["lvl"], "info") where log.cache["lvl"] == nil and log.attributes["@t"] != nil''
      ''set(log.cache["lvl"], "error") where log.cache["lvl"] == nil and log.cache["json"] == true and log.attributes["err"] != nil and log.attributes["v"] == nil''
      ''set(log.cache["lvl"], "info") where log.cache["lvl"] == nil and log.cache["json"] == true and log.attributes["v"] != nil''
    ]
    # Severity; anything unmapped keeps its own spelling.
    ++ forKeys severities (s: [
      ''set(log.severity_number, SEVERITY_NUMBER_${s.number}) where IsMatch(log.cache["lvl"], "${s.regex}")''
      ''set(log.severity_text, "${s.number}") where IsMatch(log.cache["lvl"], "${s.regex}")''
    ])
    ++ [
      ''set(log.severity_text, ToUpperCase(log.cache["lvl"])) where log.cache["lvl"] != nil and log.severity_number == SEVERITY_NUMBER_UNSPECIFIED''
    ]
    # App timestamps: the CRI timestamp is the record time.
    ++ forKeys [ "time" "ts" "timestamp" "@t" ] (k: [
      ''delete_key(log.attributes, "${k}") where log.cache["json"] == true''
    ])
    ++ [
      ''delete_key(log.attributes, "t") where log.cache["json"] == true and resource.attributes["k8s.container.name"] == "grafana"''
    ]
    # Code location → code.*, from "path:line" strings.
    ++ forKeys [ "caller" "source" ] (k: [
      ''merge_maps(log.cache, ExtractPatterns(log.attributes["${k}"], "^(?P<${k}_file>.+):(?P<${k}_line>\\d+)$"), "upsert") where IsString(log.attributes["${k}"])''
      ''set(log.attributes["code.file.path"], log.cache["${k}_file"]) where log.cache["${k}_file"] != nil''
      ''set(log.attributes["code.line.number"], Int(log.cache["${k}_line"])) where log.cache["${k}_line"] != nil''
      ''delete_key(log.attributes, "${k}") where log.cache["${k}_file"] != nil''
    ])
    ++ [
      # slog's map form of source.
      ''set(log.attributes["code.function.name"], log.attributes["source"]["function"]) where IsMap(log.attributes["source"])''
      ''set(log.attributes["code.file.path"], log.attributes["source"]["file"]) where IsMap(log.attributes["source"])''
      ''set(log.attributes["code.line.number"], log.attributes["source"]["line"]) where IsMap(log.attributes["source"])''
      ''delete_key(log.attributes, "source") where IsMap(log.attributes["source"])''
      # Rust tracing.
      ''set(log.attributes["code.file.path"], log.attributes["filename"]) where log.attributes["filename"] != nil''
      ''delete_key(log.attributes, "filename")''
      ''set(log.attributes["code.line.number"], log.attributes["line_number"]) where log.attributes["line_number"] != nil''
      ''delete_key(log.attributes, "line_number")''
      # Envoy process logs emit the line as a string.
      ''set(log.attributes["code.line.number"], Int(log.attributes["code.line.number"])) where IsString(log.attributes["code.line.number"])''
    ]
    # Errors → exception.*
    ++ forKeys [ "error" "err" ] (k: [
      ''set(log.attributes["exception.message"], log.attributes["${k}"]) where log.attributes["exception.message"] == nil and IsString(log.attributes["${k}"])''
      ''delete_key(log.attributes, "${k}") where IsString(log.attributes["${k}"])''
    ])
    ++ forKeys [ "stacktrace" "stack" "@x" ] (k: [
      ''set(log.attributes["exception.stacktrace"], log.attributes["${k}"]) where log.attributes["exception.stacktrace"] == nil and IsString(log.attributes["${k}"])''
      ''delete_key(log.attributes, "${k}") where IsString(log.attributes["${k}"])''
    ])
    # Logger name → logger.name: no semconv attribute, and scope can't be set per record.
    ++ forKeys [ "logger" "target" "subsys" ] (k: [
      ''set(log.attributes["logger.name"], log.attributes["${k}"]) where log.attributes["logger.name"] == nil and IsString(log.attributes["${k}"])''
      ''delete_key(log.attributes, "${k}") where IsString(log.attributes["${k}"])''
    ])
    ++ [
      # zigbee2mqtt's "<namespace>: <message>".
      ''merge_maps(log.cache, ExtractPatterns(log.body, "^(?P<z2m_ns>[A-Za-z0-9:_-]+): (?P<z2m_msg>[\\s\\S]*)$"), "upsert") where resource.attributes["k8s.container.name"] == "zigbee2mqtt" and IsString(log.body)''
      ''set(log.attributes["logger.name"], log.cache["z2m_ns"]) where log.cache["z2m_ns"] != nil''
      ''set(log.body, log.cache["z2m_msg"]) where log.cache["z2m_msg"] != nil''

      # CRI noise; log.iostream is semconv and stays.
      ''delete_key(log.attributes, "logtag")''
      ''delete_key(log.attributes, "log.file.path")''
    ];
in
{
  den.aspects.kubernetes.monitoring.opentelemetry-collector.k8s-manifests =
    { charts, cluster, ... }:
    {
      podSecurity.namespaces.monitoring = "privileged";

      applications.opentelemetry-collector = {
        namespace = "monitoring";

        # vlsingle is reached through victoria-metrics' monitoring-internal policy.
        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          # By release: the syslog gateway shares the chart's name label.
          opentelemetry-collector = mkPolicy { "app.kubernetes.io/instance" = "opentelemetry-collector"; } {
            egress = [ apiserverEgress ];
          };
        };

        helm.releases.opentelemetry-collector = {
          chart = charts.open-telemetry.opentelemetry-collector;
          values = {
            fullnameOverride = "opentelemetry-collector";
            mode = "daemonset";
            image.repository = "otel/opentelemetry-collector-k8s";

            presets.logsCollection = {
              enabled = true;
              storeCheckpoints = true;
              includeCollectorLogs = true;
            };
            presets.kubernetesAttributes.enabled = true;

            # The defaults are hostPorts.
            ports = {
              otlp.enabled = false;
              otlp-http.enabled = false;
              jaeger-compact.enabled = false;
              jaeger-thrift.enabled = false;
              jaeger-grpc.enabled = false;
              zipkin.enabled = false;
            };

            # GOMEMLIMIT and memory_limiter key off the memory limit.
            resources = {
              requests = {
                cpu = "20m";
                memory = "96Mi";
              };
              limits.memory = "192Mi";
            };

            config = {
              receivers = {
                otlp = null;
                jaeger = null;
                zipkin = null;
                prometheus = null;
                # Replaces the preset's list, so it repeats its container parser.
                file_log.operators = [
                  {
                    id = "container-parser";
                    type = "container";
                    max_log_size = 102400;
                  }
                  # A root line starts with a span or event, children with tree glyphs.
                  {
                    id = "kanidm-recombine";
                    type = "recombine";
                    "if" = ''resource["k8s.container.name"] == "kanidm"'';
                    combine_field = "body";
                    is_first_entry = ''body not matches "^[0-9a-f-]{36} [A-Z ]{8} [ ┝┕│]"'';
                  }
                ];
              };
              exporters.debug = null;

              # Replaces the preset's list.
              processors.k8s_attributes = {
                wait_for_metadata = true;
                extract.metadata = [
                  "k8s.namespace.name"
                  "k8s.pod.name"
                  "k8s.pod.uid"
                  "k8s.node.name"
                  "k8s.deployment.name"
                  "k8s.statefulset.name"
                  "k8s.daemonset.name"
                  "k8s.cronjob.name"
                  "k8s.job.name"
                  "k8s.container.name"
                  "container.image.name"
                  "container.image.tags"
                  "service.name"
                  "service.namespace"
                  "service.version"
                  "service.instance.id"
                ];
                extract.labels = [
                  {
                    tag_name = "app.kubernetes.io/managed-by";
                    key = "app.kubernetes.io/managed-by";
                    from = "pod";
                  }
                ];
              };
              processors."resource/cluster".attributes = [
                {
                  key = "k8s.cluster.name";
                  value = cluster.name;
                  action = "insert";
                }
              ];
              # Otherwise kopiur's Job pods get a new service.name every run.
              processors."transform/resource" = {
                error_mode = "ignore";
                log_statements = [
                  {
                    context = "resource";
                    statements = [
                      ''set(resource.attributes["service.name"], "kopiur-mover") where resource.attributes["app.kubernetes.io/managed-by"] == "kopiur"''
                      ''delete_key(resource.attributes, "app.kubernetes.io/managed-by")''
                    ];
                  }
                ];
              };
              processors."transform/logs" = {
                error_mode = "ignore";
                log_statements = transformStatements;
              };

              exporters."otlphttp/victorialogs" = {
                logs_endpoint = "http://vlsingle-victoria-metrics.monitoring.svc.cluster.local.:9428/insert/opentelemetry/v1/logs";
                # service.name is a function of the pod: no extra streams.
                headers."VL-Stream-Fields" = "k8s.namespace.name,service.name,k8s.pod.name,k8s.container.name";
                # Queued logs survive a VLSingle restart.
                sending_queue.storage = "file_storage";
              };

              service.pipelines = {
                metrics = null;
                traces = null;
                # Keeps the preset from prepending k8s_attributes ahead of memory_limiter.
                logs = {
                  receivers = [ ];
                  processors = [
                    "memory_limiter"
                    "k8s_attributes"
                    "resource/cluster"
                    "transform/resource"
                    "transform/logs"
                    "batch"
                  ];
                  exporters = [ "otlphttp/victorialogs" ];
                };
              };
              service.telemetry.logs.encoding = "json";
            };
          };
        };
      };
    };
}
