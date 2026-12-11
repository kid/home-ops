# Knot Resolver: the fleet's recursive resolver, so DNS depends on no public resolver.
# rb5009 forwards to its LoadBalancer IP and falls back to Quad9 through Netwatch (routeros/dns.nix).
_:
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
  tag = "v6.5.1@sha256:f612abe1200a1f685493d1f95dd04a56e0f602007be97c6460db30070d7afec1";
  image = "docker.io/cznic/knot-resolver:${tag}";

  # JSON is YAML; the manager validates it on start.
  config = builtins.toJSON {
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
  };
in
{
  den.aspects.kubernetes.knot-resolver.k8s-manifests =
    { cluster, ... }:
    {
      applications.${name} = {
        inherit namespace;

        resources = {
          configMaps.${name}.data."config.yaml" = config;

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
            # Two pods keep DNS up through a rollout, so Netwatch doesn't fail over.
            replicas = 2;
            strategy.rollingUpdate = {
              maxUnavailable = 0;
              maxSurge = 1;
            };
            selector.matchLabels = labels;
            template = {
              metadata = {
                inherit labels;
                annotations."checksum/config" = builtins.hashString "sha256" config;
              };
              spec = {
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
        };
      };
    };
}
