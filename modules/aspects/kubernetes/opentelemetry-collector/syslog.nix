# Syslog gateway: an OTel collector Deployment that receives syslog at the
# cluster's `syslog` LoadBalancer address, maps it to the OTel names the pod
# logs use (host.name, service.name, severity) and ships OTLP to VLSingle.
# Kept apart from the DaemonSet (default.nix), which runs as root with host
# mounts, because it listens to the IoT network; and the k8s distribution
# has no syslog receiver.
#
# RouterOS devices (routeros/logging.nix) send untagged BSD syslog over UDP
# to 5514: its TCP framing has no delimiter. Hosts send to 514, UDP or TCP.
{ config, lib, ... }:
let
  name = "opentelemetry-collector-syslog";
  namespace = "monitoring";
  # Syslog hosts, by den.devices name: CoreELEC's rsyslog add-on.
  hostSenders = [ "coreelec" ];

  ports = {
    routeros = 5514;
    hosts = 5515;
  };

  severities = [
    {
      from = "TRACE";
      to = "DEBUG";
    }
    {
      from = "DEBUG";
      to = "INFO";
    }
    {
      from = "INFO";
      to = "WARN";
    }
    {
      from = "WARN";
      to = "ERROR";
    }
    {
      from = "ERROR";
      to = "FATAL";
    }
  ];

  # The syslog parser's attributes → OTel names; severity text as the pod
  # logs spell it (the parser leaves syslog's "err", "info", ...).
  syslogStatements = [
    ''set(log.attributes["host.name"], log.attributes["hostname"]) where log.attributes["hostname"] != nil''
    ''set(log.attributes["service.name"], log.attributes["appname"]) where log.attributes["appname"] != nil''
    ''set(log.attributes["process.pid"], Int(log.attributes["proc_id"])) where IsString(log.attributes["proc_id"]) and IsMatch(log.attributes["proc_id"], "^[0-9]+$")''
    ''set(log.attributes["syslog.facility"], log.attributes["facility_text"]) where log.attributes["facility_text"] != nil''
    ''set(log.body, log.attributes["message"]) where log.attributes["message"] != nil''
  ]
  ++ map (k: ''delete_key(log.attributes, "${k}")'') [
    "hostname"
    "appname"
    "proc_id"
    "message"
    "facility"
    "facility_text"
    "priority"
  ]
  ++ map (
    s:
    ''set(log.severity_text, "${s.from}") where log.severity_number >= SEVERITY_NUMBER_${s.from} and log.severity_number < SEVERITY_NUMBER_${s.to}''
  ) severities
  ++ [
    ''set(log.severity_text, "FATAL") where log.severity_number >= SEVERITY_NUMBER_FATAL''
  ];

  syslogReceiver = transport: port: {
    protocol = "rfc3164";
    # BSD timestamps carry no time zone: the devices' (routeros/base.nix).
    location = "Europe/Brussels";
    ${transport}.listen_address = "0.0.0.0:${toString port}";
  };
in
{
  # CoreELEC is on IotInternet; Management (the RouterOS devices) already
  # forwards everywhere. See modules/den/quirks/firewall.nix.
  den.aspects.kubernetes.opentelemetry-collector-syslog.firewall =
    { cluster, ... }:
    hostSenders
    |> map (
      device:
      let
        d = config.den.devices.${device};
      in
      {
        inherit ((lib.head d.interfaces)) network;
        forward =
          map
            (protocol: {
              action = "accept";
              src_address = d.address;
              dst_address = cluster.networks.loadBalancer.assignments.syslog;
              dst_port = 514;
              inherit protocol;
              comment = "Allow ${device} to send syslog to the ${cluster.name} syslog gateway (${protocol})";
            })
            [
              "udp"
              "tcp"
            ];
      }
    );

  den.aspects.kubernetes.opentelemetry-collector-syslog.k8s-manifests =
    { charts, cluster, ... }:
    {
      applications.${name} = {
        inherit namespace;

        # vlsingle is reached through victoria-metrics' monitoring-internal policy.
        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          ${name} = mkPolicy { "app.kubernetes.io/instance" = name; } {
            ingress = [
              {
                fromCIDR = lib.mapAttrsToList (_: d: "${d.routerosEndpoint}/32") config.den.routerosDevices;
                toPorts = [
                  {
                    ports = [
                      {
                        port = toString ports.routeros;
                        protocol = "UDP";
                      }
                    ];
                  }
                ];
              }
              {
                fromCIDR = map (device: "${config.den.devices.${device}.address}/32") hostSenders;
                toPorts = tcpUdp [ ports.hosts ];
              }
            ];
          };
        };

        helm.releases.${name} = {
          chart = charts.open-telemetry.opentelemetry-collector;
          values = {
            fullnameOverride = name;
            mode = "deployment";
            replicaCount = 1;
            # Same chart, same appVersion tag as the DaemonSet's image.
            image.repository = "otel/opentelemetry-collector-contrib";

            podSecurityContext = {
              runAsNonRoot = true;
              seccompProfile.type = "RuntimeDefault";
            };
            securityContext = {
              allowPrivilegeEscalation = false;
              readOnlyRootFilesystem = true;
              capabilities.drop = [ "ALL" ];
            };

            ports = {
              otlp.enabled = false;
              otlp-http.enabled = false;
              jaeger-compact.enabled = false;
              jaeger-thrift.enabled = false;
              jaeger-grpc.enabled = false;
              zipkin.enabled = false;
              syslog-routeros = {
                enabled = true;
                containerPort = ports.routeros;
                servicePort = ports.routeros;
                protocol = "UDP";
              };
              syslog-udp = {
                enabled = true;
                containerPort = ports.hosts;
                servicePort = 514;
                protocol = "UDP";
              };
              syslog-tcp = {
                enabled = true;
                containerPort = ports.hosts;
                servicePort = 514;
                protocol = "TCP";
              };
            };

            # Local keeps the senders' addresses for the policy above.
            service = {
              type = "LoadBalancer";
              externalTrafficPolicy = "Local";
              annotations = cluster.methods.lbIpamAnnotations "syslog";
            };

            # The export queue, across VLSingle restarts (not this pod's).
            extraVolumes = [
              {
                name = "storage";
                emptyDir = { };
              }
            ];
            extraVolumeMounts = [
              {
                name = "storage";
                mountPath = "/var/lib/otelcol";
              }
            ];

            resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "128Mi";
            };

            config = {
              receivers = {
                otlp = null;
                jaeger = null;
                zipkin = null;
                prometheus = null;
                "syslog/routeros" = syslogReceiver "udp" ports.routeros;
                "syslog/udp" = syslogReceiver "udp" ports.hosts;
                "syslog/tcp" = syslogReceiver "tcp" ports.hosts;
              };
              exporters.debug = null;

              extensions.file_storage = {
                directory = "/var/lib/otelcol/file_storage";
                create_directory = true;
              };

              # RouterOS sends no tag, so the parser takes a message's first
              # word as one when it holds a colon (a MAC address, an
              # "interface:"): the message is everything after the hostname.
              processors."transform/routeros" = {
                error_mode = "ignore";
                log_statements = [
                  {
                    context = "log";
                    statements = [
                      ''merge_maps(log.cache, ExtractPatterns(log.body, "^<[0-9]{1,3}>[A-Z][a-z]{2} [ 0-9][0-9] [0-9]{2}:[0-9]{2}:[0-9]{2} [^ ]+ (?P<message>[\\s\\S]*)$"), "upsert") where IsString(log.body)''
                      ''set(log.attributes["message"], log.cache["message"]) where log.cache["message"] != nil''
                      ''set(log.attributes["appname"], "routeros")''
                    ];
                  }
                ];
              };
              processors."transform/syslog" = {
                error_mode = "ignore";
                log_statements = [
                  {
                    context = "log";
                    statements = syslogStatements;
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

              exporters."otlphttp/victorialogs" = {
                logs_endpoint = "http://vlsingle-victoria-metrics.monitoring.svc.cluster.local.:9428/insert/opentelemetry/v1/logs";
                headers."VL-Stream-Fields" = "host.name,service.name";
                sending_queue.storage = "file_storage";
              };

              service = {
                extensions = [
                  "health_check"
                  "file_storage"
                ];
                pipelines = {
                  metrics = null;
                  traces = null;
                  logs = null;
                  "logs/routeros" = {
                    receivers = [ "syslog/routeros" ];
                    processors = [
                      "memory_limiter"
                      "transform/routeros"
                      "transform/syslog"
                      "resource/cluster"
                      "batch"
                    ];
                    exporters = [ "otlphttp/victorialogs" ];
                  };
                  "logs/hosts" = {
                    receivers = [
                      "syslog/udp"
                      "syslog/tcp"
                    ];
                    processors = [
                      "memory_limiter"
                      "transform/syslog"
                      "resource/cluster"
                      "batch"
                    ];
                    exporters = [ "otlphttp/victorialogs" ];
                  };
                };
                telemetry.logs.encoding = "json";
              };
            };
          };
        };
      };
    };
}
