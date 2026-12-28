# Cloudflare Tunnel. mkGatewayTunnelRoute goes through the apps Gateway so its
# SecurityPolicies apply; HTTPRoutes straight to a Service bypass them.
_:
let
  gatewayNamespace = "envoy-gateway-system";
  gatewayService = "apps-tunnel";
  # Let's Encrypt roots only: the tunnel proxy caps each route's config at 1 MiB.
  caRoots = "letsencrypt-roots";
  # Envoy routes by Host whatever the SNI, as long as wildcard-tls covers it.
  sni = cluster: cluster.methods.mkAppHostname "apps-gateway";
in
{
  den.clusterMethods.mkGatewayTunnelRoute = _: hostname: {
    metadata.labels."home-ops.dev/public-dns" = "true";
    spec = {
      parentRefs = [
        {
          group = "gateway.networking.k8s.io";
          kind = "Gateway";
          name = "cloudflare-tunnel";
          namespace = "cloudflare-tunnel-system";
        }
      ];
      hostnames = [ hostname ];
      rules = [
        {
          backendRefs = [
            {
              group = "";
              kind = "Service";
              name = gatewayService;
              port = 443;
              weight = 1;
            }
          ];
        }
      ];
    };
  };

  den.aspects.kubernetes.cloudflare-tunnel-system.cloudflared.k8s-manifests =
    {
      charts,
      cluster,
      ...
    }:
    {
      applications.cloudflare-tunnel-gateway = {
        namespace = "cloudflare-tunnel-system";
        flux.dependsOn = [ "external-secrets-config" ];

        helm.releases.cloudflare-tunnel-gateway-controller = {
          chart = charts.lexfrei.cloudflare-tunnel-gateway-controller;
          values = {
            # No-API mode: the proxy routes from the pushed routes; the API only fed the dashboard.
            gatewayClassConfig = {
              create = true;
              tunnelID = cluster.cloudflare.tunnelId;
              noAPIMode = true;
            };
            # One shared Gateway: drops cluster-wide Secret access and Deployment/HPA/NetworkPolicy writes.
            perGatewayDataPlanes.enabled = false;
            # One replica and a maxSurge 0 rollout never overlap; a lease would only stall
            # reconciles after each restart and exit the controller on API server blips.
            leaderElection.enabled = false;
            proxy.tunnelTokenSecretRef.name = "cloudflare-tunnel-connector-token";
            proxy.tunnelTokenFromFile = true;
            resources = {
              requests = {
                cpu = "10m";
                memory = "128Mi";
              };
              limits = {
                cpu = null;
                memory = "256Mi";
              };
            };
            proxy.resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits = {
                cpu = null;
                memory = "128Mi";
              };
            };
          };
        };

        resources = {
          ciliumNetworkPolicies =
            with cluster.methods.netpol;
            let
              proxy = {
                "app.kubernetes.io/name" = "cloudflare-tunnel-gateway-controller-proxy";
              };
            in
            {
              cloudflare-tunnel-gateway-controller =
                mkPolicy { "app.kubernetes.io/name" = "cloudflare-tunnel-gateway-controller"; }
                  {
                    egress = [
                      apiserverEgress
                      (toPods proxy [ 8081 ])
                    ];
                  };
              cloudflare-tunnel-gateway-controller-proxy = mkPolicy proxy {
                egress = [
                  {
                    toEntities = [ "world" ];
                    toPorts = tcpUdp [ 7844 ];
                  }
                  # cloudflared bootstrap (v6): edge trust and server names, before connecting.
                  (fqdnEgress [ "api.cftunnel.com" ] [ 443 ])
                  clusterEgress
                ];
              };
            };

          externalSecrets.cloudflare-tunnel-connector-token.spec = {
            secretStoreRef = {
              name = "onepassword";
              kind = "ClusterSecretStore";
            };
            target.name = "cloudflare-tunnel-connector-token";
            data = [
              {
                secretKey = "tunnel-token";
                remoteRef.key = "cloudflared-tunnel-credentials/credentials/tunnel-token";
              }
            ];
          };

          gateways.cloudflare-tunnel.spec = {
            gatewayClassName = "cloudflare-tunnel";
            listeners = [
              {
                name = "https";
                protocol = "HTTPS";
                port = 443;
                allowedRoutes.namespaces.from = "All";
              }
            ];
          };
        };
      };

      # The apps Gateway's Envoy pods; wss makes the tunnel pass WebSocket upgrades.
      applications.envoy-gateway.resources = {
        services.${gatewayService}.spec = {
          selector = {
            "app.kubernetes.io/name" = "envoy";
            "gateway.envoyproxy.io/owning-gateway-name" = "apps";
            "gateway.envoyproxy.io/owning-gateway-namespace" = gatewayNamespace;
          };
          ports = [
            {
              name = "https";
              port = 443;
              # Envoy Gateway remaps privileged listener ports to 10000 + port.
              targetPort = 10443;
              protocol = "TCP";
              appProtocol = "kubernetes.io/wss";
            }
          ];
        };

        backendTLSPolicies.${gatewayService}.spec = {
          targetRefs = [
            {
              group = "";
              kind = "Service";
              name = gatewayService;
            }
          ];
          validation = {
            hostname = sni cluster;
            caCertificateRefs = [
              {
                group = "";
                kind = "ConfigMap";
                name = caRoots;
              }
            ];
          };
        };

        configMaps.${caRoots}.data."ca.crt" = builtins.readFile ./isrg-roots.pem;
      };
    };
}
