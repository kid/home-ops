# CrowdSec on the apps Gateway's access log: the agent tails Envoy's requests
# from VictoriaLogs and the stock HTTP scenarios turn them into alerts, in
# simulation. Nothing enforces decisions yet. The central API is off: nothing
# is shared, and only local decisions exist.
{ config, lib, ... }:
let
  namespace = "crowdsec";
  release = "crowdsec";
  lapiPort = 8080;
  metricsPort = 6060;

  # The chart's shared secrets; the generator keeps them alphanumeric for its YAML substitution.
  lapiSecret = {
    item = "crowdsec-lapi-secret";
    field = "secret";
    length = 80;
    special = false;
  };
  registrationToken = {
    item = "crowdsec-registration-token";
    field = "token";
    length = 64;
    special = false;
  };

  lapiLabels = {
    k8s-app = release;
    type = "lapi";
  };
  agentLabels = {
    k8s-app = release;
    type = "agent";
  };

  # Everything else, LAN and pods, is the fleet's own traffic through the same Gateway.
  publicRequests =
    cluster:
    lib.concatStringsSep " " [
      "k8s.namespace.name:envoy-gateway-system k8s.container.name:envoy http.response.status_code:*"
      ''-client.address:ipv4_range("${config.den.fleet.cidrBase}")''
      ''-client.address:ipv4_range("${cluster.networks.pods.cidr}")''
    ];
  # Only _msg reaches CrowdSec: repack the fields envoy-access.yaml reads into it.
  acquisitionQuery =
    cluster:
    lib.concatStringsSep " | " [
      (publicRequests cluster)
      "rename client.address as remote_addr, http.request.method as verb, server.address as target_fqdn, url.path as request, http.response.status_code as status, user_agent.original as http_user_agent, http.response.body.size as body_bytes_sent"
      "pack_json fields (_time, remote_addr, verb, target_fqdn, request, status, http_user_agent, body_bytes_sent) as _msg"
    ];

  rawParser = {
    name = "home-ops/envoy-raw";
    description = "Mark the VictoriaLogs-acquired Envoy access log lines";
    filter = "evt.Line.Labels.type == 'envoy'";
    onsuccess = "next_stage";
    statics = [
      {
        parsed = "program";
        value = "envoy";
      }
      {
        parsed = "message";
        expression = "evt.Line.Raw";
      }
    ];
  };
  # The fields crowdsecurity/nginx-logs sets, which the http-logs enricher and HTTP scenarios read.
  accessParser = {
    name = "home-ops/envoy-access";
    description = "Parse the Envoy Gateway access log lines repacked as JSON";
    filter = "evt.Parsed.program == 'envoy'";
    onsuccess = "next_stage";
    statics =
      (
        [
          "remote_addr"
          "verb"
          "target_fqdn"
          "request"
          "status"
          "http_user_agent"
          "body_bytes_sent"
        ]
        |> map (field: {
          parsed = field;
          expression = ''JsonExtract(evt.Parsed.message, "${field}")'';
        })
      )
      ++ [
        {
          target = "evt.StrTime";
          expression = ''JsonExtract(evt.Parsed.message, "_time")'';
        }
        {
          meta = "log_type";
          value = "http_access-log";
        }
        {
          meta = "service";
          value = "http";
        }
        {
          meta = "source_ip";
          expression = "evt.Parsed.remote_addr";
        }
        {
          meta = "http_status";
          expression = "evt.Parsed.status";
        }
        {
          meta = "http_path";
          expression = "evt.Parsed.request";
        }
        {
          meta = "http_verb";
          expression = "evt.Parsed.verb";
        }
        {
          meta = "http_user_agent";
          expression = "evt.Parsed.http_user_agent";
        }
        {
          meta = "target_fqdn";
          expression = "evt.Parsed.target_fqdn";
        }
      ];
  };
in
{
  den.aspects.kubernetes.crowdsec = {
    generated-secrets = _: [
      lapiSecret
      registrationToken
    ];

    k8s-manifests =
      {
        charts,
        cluster,
        config,
        ...
      }:
      let
        fromCrowdsec = labels: ports: {
          fromEndpoints = [
            {
              matchLabels = labels // {
                "k8s:io.kubernetes.pod.namespace" = namespace;
              };
            }
          ];
          toPorts = cluster.methods.netpol.tcp ports;
        };
      in
      {
        # The chart's images run as root.
        podSecurity.namespaces.${namespace} = "baseline";

        # The agent's VictoriaLogs reads.
        applications.victoria-metrics.resources.ciliumNetworkPolicies.vlsingle-crowdsec =
          cluster.methods.netpol.mkPolicy { "app.kubernetes.io/name" = "vlsingle"; }
            {
              ingress = [ (fromCrowdsec agentLabels [ 9428 ]) ];
            };

        applications.crowdsec = {
          inherit namespace;
          flux.dependsOn = [
            "external-secrets-config"
            "grafana-operator"
          ];

          helm.releases.${release} = {
            chart = charts.crowdsec.crowdsec;
            # The chart's `helm test` Pods have no switch; Flux would run them as plain Pods.
            transformer =
              manifests:
              manifests
              |> lib.filter (m: (m.metadata.annotations."helm.sh/hook" or "") != "test")
              |> config.nixidy.defaults.helm.transformer;
            values = {
              # The chart's `docker` default mounts a hostPath, which the baseline namespace rejects.
              container_runtime = "containerd";
              secrets.externalSecret = {
                name = "crowdsec-lapi";
                csLapiSecretKey = "csLapiSecret";
                registrationTokenKey = "registrationToken";
              };

              config = {
                parsers = {
                  s00-raw."envoy-raw.yaml" = builtins.toJSON rawParser;
                  s01-parse."envoy-access.yaml" = builtins.toJSON accessParser;
                };
                # Log-only until the scenarios have proven themselves on this traffic.
                "simulation.yaml" = "simulation: true\n";
                "config.yaml.local" = builtins.toJSON {
                  api.server.auto_registration = {
                    enabled = true;
                    token = "\${REGISTRATION_TOKEN}";
                    allowed_ranges = [ cluster.networks.pods.cidr ];
                  };
                };
              };

              lapi = {
                env = [
                  {
                    name = "DISABLE_ONLINE_API";
                    value = "true";
                  }
                ];
                persistentVolume = lib.genAttrs [ "data" "config" ] (_: {
                  storageClassName = cluster.storage.replicatedClass;
                  accessModes = [ "ReadWriteOncePod" ];
                });
                metrics.serviceMonitor.enabled = true;
                resources = {
                  requests = {
                    cpu = "10m";
                    memory = "128Mi";
                  };
                  limits.memory = "256Mi";
                };
              };

              agent = {
                isDeployment = true;
                hostVarLog = false;
                additionalAcquisition = [
                  {
                    source = "victorialogs";
                    mode = "tail";
                    url = "http://vlsingle-victoria-metrics.monitoring.svc:9428/";
                    query = acquisitionQuery cluster;
                    labels.type = "envoy";
                  }
                ];
                env = [
                  {
                    name = "COLLECTIONS";
                    value = "crowdsecurity/base-http-scenarios";
                  }
                ];
                metrics.serviceMonitor.enabled = true;
                resources = {
                  requests = {
                    cpu = "10m";
                    memory = "128Mi";
                  };
                  limits.memory = "256Mi";
                };
              };
            };
          };

          resources = {
            externalSecrets = {
              crowdsec-lapi.spec = {
                secretStoreRef = {
                  name = "onepassword";
                  kind = "ClusterSecretStore";
                };
                target.name = "crowdsec-lapi";
                data = [
                  {
                    secretKey = "csLapiSecret";
                    remoteRef.key = "${lapiSecret.item}/credentials/${lapiSecret.field}";
                  }
                  {
                    secretKey = "registrationToken";
                    remoteRef.key = "${registrationToken.item}/credentials/${registrationToken.field}";
                  }
                ];
              };
            };

            # `cscli metrics` as a dashboard: engine, LAPI, decisions and bouncers.
            grafanaDashboards.crowdsec.spec = {
              instanceSelector.matchLabels.dashboards = "grafana";
              allowCrossNamespaceImport = true;
              grafanaCom = {
                id = 21419;
                revision = 6;
              };
              datasources = [
                {
                  inputName = "DS_PROMETHEUS";
                  datasourceName = "Prometheus";
                }
              ];
            };

            ciliumNetworkPolicies = with cluster.methods.netpol; {
              crowdsec-lapi = mkPolicy lapiLabels {
                ingress = [
                  (fromPods agentLabels [ lapiPort ])
                  (scrapeIngress [ metricsPort ])
                ];
                egress = [ (fqdnEgress [ "cdn-hub.crowdsec.net" "hub-data.crowdsec.net" ] [ 443 ]) ];
              };
              crowdsec-agent = mkPolicy agentLabels {
                ingress = [ (scrapeIngress [ metricsPort ]) ];
                egress = [
                  (toPods lapiLabels [ lapiPort ])
                  {
                    toEndpoints = [
                      {
                        matchLabels = {
                          "app.kubernetes.io/name" = "vlsingle";
                          "k8s:io.kubernetes.pod.namespace" = "monitoring";
                        };
                      }
                    ];
                    toPorts = tcp [ 9428 ];
                  }
                  # cscli asks version.crowdsec.net which hub branch to install from.
                  (fqdnEgress
                    [
                      "cdn-hub.crowdsec.net"
                      "hub-data.crowdsec.net"
                      "version.crowdsec.net"
                    ]
                    [ 443 ]
                  )
                ];
              };
            };
          };
        };
      };
  };
}
