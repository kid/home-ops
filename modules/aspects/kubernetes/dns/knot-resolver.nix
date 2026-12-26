# Knot Resolver: the fleet's recursive resolver, so DNS depends on no public resolver.
# rb5009 forwards to its LoadBalancer IP and falls back to Quad9 through Netwatch (routeros/dns.nix).
{ config, lib, ... }:
let
  name = "knot-resolver";
  namespace = "dns";
  labels."app.kubernetes.io/name" = name;
  metricsLabels = labels // {
    "app.kubernetes.io/component" = "metrics";
  };
  # Unprivileged: port 53 is the Service's, mapped to this one.
  dnsPort = 5353;
  managementPort = 5000;
  uid = 1000;
  # renovate: datasource=docker depName=docker.io/cznic/knot-resolver
  tag = "v6.5.1@sha256:e9761a15d3d25ff55dde4fc323679d378934b99dc78e640b0c896a7db23690dd";
  image = "docker.io/cznic/knot-resolver:${tag}";

  # JSON is YAML; the manager validates it on start.
  resolverConfig = builtins.toJSON {
    workers = 2;
    # The management API also serves /metrics; the policy below only lets vmagent reach it.
    management.interface = "0.0.0.0@${toString managementPort}";
    network = {
      listen = [ { interface = "0.0.0.0@${toString dnsPort}"; } ];
      # The cluster has no IPv6 egress.
      do-ipv6 = false;
    };
    options.serve-stale = true;
    cache = {
      size-max = "100M";
      prefetch.expiring = true;
    };
    logging.level = "notice";
    # The default, lazy, only starts counting at the first scrape after each start.
    monitoring.metrics = "always";
  };

  # Grafana.com's Knot Resolver dashboards query 5.x metric names; these are 6.x's.
  dashboard =
    let
      datasource = {
        type = "victoriametrics-metrics-datasource";
        uid = "vm-metrics";
      };
      rate = metric: "sum(rate(${metric}[$__rate_interval]))";
      # resolver_request_total also counts kresd's own sub-requests (priming, trust anchors, prefetch).
      clientRequests =
        by:
        "sum${by} (rate(resolver_request_udp_total[$__rate_interval]) + rate(resolver_request_tcp_total[$__rate_interval]))";
      ratio = metric: "${rate metric} / ${rate "resolver_answer_total"}";
      quantile =
        q:
        "histogram_quantile(${q}, sum by (le) (rate(resolver_response_latency_bucket[$__rate_interval])))";
      target = expr: legendFormat: { inherit datasource expr legendFormat; };
      panel =
        {
          id,
          title,
          type,
          unit,
          gridPos,
          targets,
        }:
        {
          inherit
            id
            title
            type
            datasource
            gridPos
            ;
          targets = lib.imap0 (i: t: t // { refId = lib.elemAt [ "A" "B" "C" "D" ] i; }) targets;
          fieldConfig = {
            defaults.unit = unit;
            overrides = [ ];
          };
        };
      stat =
        id: title: unit: x: expr:
        panel {
          inherit id title unit;
          type = "stat";
          gridPos = {
            inherit x;
            y = 0;
            w = 6;
            h = 4;
          };
          targets = [ (target expr title) ];
        };
      graph =
        id: title: unit: x: y: targets:
        panel {
          inherit
            id
            title
            unit
            targets
            ;
          type = "timeseries";
          gridPos = {
            inherit x y;
            w = 12;
            h = 8;
          };
        };
    in
    builtins.toJSON {
      uid = name;
      title = "Knot Resolver";
      tags = [ "dns" ];
      schemaVersion = 39;
      time = {
        from = "now-24h";
        to = "now";
      };
      panels = [
        (stat 1 "Client requests" "reqps" 0 (clientRequests ""))
        (stat 2 "Cache hits" "percentunit" 6 (ratio "resolver_answer_cached_total"))
        (stat 3 "SERVFAIL" "percentunit" 12 (ratio "resolver_answer_rcode_servfail_total"))
        (stat 4 "Latency p95" "s" 18 (quantile "0.95"))
        (graph 5 "Requests by pod" "reqps" 0 4 [
          (target (clientRequests " by (pod)") "{{pod}}")
        ])
        (graph 6 "Answers by rcode" "reqps" 12 4 [
          (target (rate "resolver_answer_rcode_noerror_total") "NOERROR")
          (target (rate "resolver_answer_rcode_nodata_total") "NODATA")
          (target (rate "resolver_answer_rcode_nxdomain_total") "NXDOMAIN")
          (target (rate "resolver_answer_rcode_servfail_total") "SERVFAIL")
        ])
        (graph 7 "Latency" "s" 0 12 [
          (target (quantile "0.5") "p50")
          (target (quantile "0.95") "p95")
          (target (quantile "0.99") "p99")
        ])
        # Stale answers mean upstream resolution is failing and serve-stale is covering for it.
        (graph 8 "Cached, stale and DNSSEC-validated answers" "percentunit" 12 12 [
          (target (ratio "resolver_answer_cached_total") "cached")
          (target (ratio "resolver_answer_stale_total") "stale")
          (target (ratio "resolver_answer_flag_ad_total") "validated (AD)")
        ])
      ];
    };
in
{
  den.aspects.kubernetes.dns.knot-resolver.k8s-manifests =
    { cluster, ... }:
    {
      applications.${name} = {
        inherit namespace;
        flux.dependsOn = [
          "victoria-metrics"
          "grafana-operator"
        ];

        resources = {
          configMaps.${name}.data."config.yaml" = resolverConfig;

          ciliumNetworkPolicies.${name} =
            with cluster.methods.netpol;
            mkPolicy labels {
              ingress = [
                {
                  # The BGP peers are the routers forwarding to the LoadBalancer IP.
                  fromCIDR = map (peer: "${peer.ip}/32") cluster.bgp.peers;
                  toPorts = tcpUdp [ dnsPort ];
                }
                (scrapeIngress [ managementPort ])
              ];
              egress = [
                {
                  toEntities = [ "world" ];
                  toPorts = tcpUdp [ 53 ];
                }
              ];
            };

          deployments.${name}.spec = {
            # One pod keeps a single cache; the surge keeps DNS up through a rollout, so Netwatch doesn't fail over.
            replicas = 1;
            strategy.rollingUpdate = {
              maxUnavailable = 0;
              maxSurge = 1;
            };
            selector.matchLabels = labels;
            template = {
              metadata = {
                inherit labels;
                annotations."checksum/config" = builtins.hashString "sha256" resolverConfig;
              };
              spec = {
                # Critical pods get oom_score_adj -997 and are evicted last, so a node OOM kills them last too.
                priorityClassName = "system-cluster-critical";
                automountServiceAccountToken = false;
                securityContext = {
                  runAsNonRoot = true;
                  runAsUser = uid;
                  runAsGroup = uid;
                  fsGroup = uid;
                  seccompProfile.type = "RuntimeDefault";
                };
                containers.${name} = {
                  inherit image;
                  securityContext = {
                    allowPrivilegeEscalation = false;
                    readOnlyRootFilesystem = true;
                    capabilities.drop = [ "ALL" ];
                  };
                  ports = {
                    dns-udp = {
                      containerPort = dnsPort;
                      protocol = "UDP";
                    };
                    dns-tcp = {
                      containerPort = dnsPort;
                      protocol = "TCP";
                    };
                    metrics.containerPort = managementPort;
                  };
                  readinessProbe = {
                    tcpSocket.port = "dns-tcp";
                    periodSeconds = 5;
                  };
                  livenessProbe = {
                    tcpSocket.port = "dns-tcp";
                    initialDelaySeconds = 10;
                    periodSeconds = 10;
                    failureThreshold = 6;
                  };
                  resources = {
                    requests = {
                      cpu = "20m";
                      memory = "128Mi";
                    };
                    # The tmpfs cache counts against it.
                    limits.memory = "384Mi";
                  };
                  volumeMounts = {
                    "/etc/knot-resolver".name = "config";
                    "/run/knot-resolver".name = "run";
                    "/var/cache/knot-resolver".name = "cache";
                    "/tmp".name = "tmp";
                  };
                };
                volumes = {
                  config.configMap.name = name;
                  run.emptyDir = { };
                  # Upstream recommends tmpfs: LMDB on disk struggles under load.
                  cache.emptyDir = {
                    medium = "Memory";
                    sizeLimit = "128Mi";
                  };
                  tmp.emptyDir = { };
                };
              };
            };
          };

          # Local keeps the router's address for the ingress rule above.
          services.${name} = {
            metadata.annotations = cluster.methods.lbIpamAnnotations name;
            spec = {
              type = "LoadBalancer";
              externalTrafficPolicy = "Local";
              selector = labels;
              ports = {
                dns-udp = {
                  port = 53;
                  targetPort = "dns-udp";
                  protocol = "UDP";
                };
                dns-tcp = {
                  port = 53;
                  targetPort = "dns-tcp";
                  protocol = "TCP";
                };
              };
            };
          };

          # Apart from the LoadBalancer, which must not expose the management API.
          services."${name}-metrics" = {
            metadata.labels = metricsLabels;
            spec = {
              selector = labels;
              ports.metrics = {
                port = managementPort;
                targetPort = "metrics";
              };
            };
          };

          vmServiceScrapes.${name}.spec = {
            selector.matchLabels = metricsLabels;
            endpoints = [
              {
                port = "metrics";
                path = "/metrics/prometheus";
              }
            ];
          };

          grafanaDashboards.${name}.spec = {
            instanceSelector.matchLabels.dashboards = "grafana";
            allowCrossNamespaceImport = true;
            json = dashboard;
          };

          # mktxp exports the routers' Netwatch probes (routeros/dns.nix); 0 means one switched to Quad9.
          # Its interface_name_format = combined appends the comment: "dns-resolver (Use 10.0.42.5 as the)".
          vmRules.${name}.spec.groups = [
            {
              inherit name;
              rules = [
                {
                  alert = "DnsResolverFallback";
                  expr = ''mktxp_netwatch_status{name=~"dns-resolver( \\(.*\\))?"} == 0'';
                  for = "2m";
                  labels.severity = "warning";
                  annotations.summary = "{{ $labels.routerboard_name }} fell back to Quad9: its dns-resolver Netwatch probe can't resolve through Knot Resolver";
                }
              ]
              # Otherwise a missing probe (not applied, or deleted by hand) keeps the alert above silent.
              # Gated on the device's own metrics: MikrotikDeviceDown covers an unreachable device.
              ++ (
                config.den.routerosDevices
                |> lib.filterAttrs (_: d: (d.aspect.routerosInputs.dns.inputs.dns_resolver or null) != null)
                |> lib.attrNames
                |> map (device: {
                  alert = "DnsResolverProbeMissing";
                  expr = ''absent_over_time(mktxp_netwatch_status{routerboard_name="${device}",name=~"dns-resolver( \\(.*\\))?"}[10m]) and on () mktxp_system_uptime{routerboard_name="${device}"}'';
                  labels = {
                    severity = "warning";
                    routerboard_name = device;
                  };
                  annotations.summary = "${device} has no dns-resolver Netwatch probe: it can't fall back to Quad9";
                })
              );
            }
          ];
        };
      };
    };
}
