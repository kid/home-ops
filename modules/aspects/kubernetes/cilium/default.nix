# Cilium CNI with kube-proxy replacement and native routing.
{ den, ... }:
{
  # cilium-agent health (9879) and Hubble gRPC (4244) bind on the host itself.
  den.aspects.kubernetes.cilium.firewall-ports = _: [
    {
      port = 9879;
      protocol = "TCP";
      description = "cilium-agent health";
      from = [
        "cluster"
        "remote-node"
      ];
    }
    {
      port = 4244;
      protocol = "TCP";
      description = "Hubble gRPC";
      from = [
        "cluster"
        "remote-node"
      ];
    }
    # Host ports: the agent, Hubble and the operator run hostNetwork.
    {
      port = 9962;
      protocol = "TCP";
      description = "cilium-agent metrics";
      from = [ "cluster" ];
    }
    {
      port = 9965;
      protocol = "TCP";
      description = "Hubble metrics";
      from = [ "cluster" ];
    }
    {
      port = 9963;
      protocol = "TCP";
      description = "cilium-operator metrics";
      from = [ "cluster" ];
    }
  ];

  den.aspects.kubernetes.cilium.k8s-manifests =
    {
      charts,
      cluster,
      lib,
      ...
    }:
    {
      applications.cilium = {
        namespace = "kube-system";
        flux.dependsOn = [ "cert-manager" ];

        # Hubble UI has no login of its own: published only behind Kanidm.
        imports = lib.optionals (cluster.includesAspect den.aspects.kubernetes.kanidm) [
          {
            resources.httpRoutes.hubble-ui.spec = {
              parentRefs = [
                {
                  group = "gateway.networking.k8s.io";
                  kind = "Gateway";
                  name = "apps";
                  namespace = "envoy-gateway-system";
                  sectionName = "https";
                }
              ];
              hostnames = [ (cluster.methods.mkAppHostname "hubble") ];
              rules = [
                {
                  backendRefs = [
                    {
                      name = "hubble-ui";
                      port = 80;
                    }
                  ];
                }
              ];
            };
          }
          (cluster.methods.mkOidcAuth {
            name = "hubble-ui";
            httpRouteName = "hubble-ui";
            hostname = cluster.methods.mkAppHostname "hubble";
            group = "admins";
          })
        ];

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          hubble-relay = mkPolicy { k8s-app = "hubble-relay"; } {
            ingress = [ (fromPods { k8s-app = "hubble-ui"; } [ 4245 ]) ];
            egress = [
              {
                toEntities = [
                  "host"
                  "remote-node"
                ];
                toPorts = tcp [ 4244 ];
              }
            ];
          };
          hubble-ui = mkPolicy { k8s-app = "hubble-ui"; } {
            ingress = [ (gatewayIngress 8081) ];
            egress = [
              apiserverEgress
              (toPods { k8s-app = "hubble-relay"; } [ 4245 ])
            ];
          };
        };

        helm.releases.cilium = {
          chart = charts.cilium.cilium;
          values = {
            kubeProxyReplacement = true;
            k8sServiceHost = "127.0.0.1";
            k8sServicePort = 6443;
            # json drops the time; the collector maps subsys to logger.name.
            logOptions.format = "json-ts";

            routingMode = "native";
            autoDirectNodeRoutes = true;
            ipv4NativeRoutingCIDR = cluster.networks.pods.cidr;

            ipam = {
              mode = "cluster-pool";
              operator.clusterPoolIPv4PodCIDRList = [ cluster.networks.pods.cidr ];
            };

            bpf.masquerade = true;
            # Apps whose home-VLAN traffic leaves from one fixed IP, for RouterOS rules.
            egressGateway.enabled = true;

            hostFirewall.enabled = true;

            rollOutCiliumPods = true;

            bgpControlPlane.enabled = true;

            # Gateway API is served by Envoy Gateway.
            envoy.enabled = false;

            resources = {
              requests = {
                cpu = "100m";
                memory = "512Mi";
              };
              limits.memory = "1Gi";
            };
            initResources.requests = {
              cpu = "10m";
              memory = "32Mi";
            };

            operator = {
              replicas = 1;
              # Registers enabled features' CRDs at start: restart it on config changes.
              rollOutPods = true;
              # Renew every 60s instead of 2s to cut etcd writes; Recreate avoids two copies.
              extraArgs = [
                "--leader-election-lease-duration=180s"
                "--leader-election-renew-deadline=120s"
                "--leader-election-retry-period=60s"
              ];
              updateStrategy = {
                type = "Recreate";
                rollingUpdate = null;
              };
              prometheus.serviceMonitor.enabled = true;
              resources = {
                requests = {
                  cpu = "10m";
                  memory = "128Mi";
                };
                limits.memory = "256Mi";
              };
            };

            prometheus = {
              enabled = true;
              serviceMonitor = {
                enabled = true;
                # nixidy renders offline; the chart's validate.yaml demands this.
                trustCRDsExist = true;
              };
            };

            hubble = {
              relay = {
                enabled = true;
                logOptions.format = "json-ts";
                resources = {
                  requests = {
                    cpu = "10m";
                    memory = "32Mi";
                  };
                  limits.memory = "128Mi";
                };
              };
              ui = {
                enabled = true;
                backend.resources = {
                  requests = {
                    cpu = "10m";
                    memory = "32Mi";
                  };
                  limits.memory = "128Mi";
                };
                frontend.resources = {
                  requests = {
                    cpu = "10m";
                    memory = "32Mi";
                  };
                  limits.memory = "64Mi";
                };
              };

              tls.auto = {
                method = "certmanager";
                certManagerIssuerRef = {
                  group = "cert-manager.io";
                  kind = "ClusterIssuer";
                  name = "cluster-ca";
                };
              };

              metrics = {
                enabled = [
                  "dns:query;ignoreAAAA"
                  "drop"
                  "tcp"
                  "flow"
                  "icmp"
                  "http"
                  "policy:sourceContext=app|workload-name|pod|reserved-identity;destinationContext=app|workload-name|pod|dns|reserved-identity;labelsContext=source_namespace,destination_namespace"
                ];
                serviceMonitor.enabled = true;
              };
            };
          };
        };
      };
    };
}
