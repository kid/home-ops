# Envoy Gateway controller and the shared "apps" Gateway.
_:
let
  hmacSecret = {
    item = "envoy-oidc-hmac";
    field = "hmac-secret";
    length = 32;
    min_numeric = 8;
    min_special = 8;
    override_special = "~!@#$%^&*()_+`-={}|[]\\:\"<>?,./";
  };
in
{
  den.clusterMethods.mkAppHostname = cluster: appName: "${appName}.${cluster.domain}";

  den.aspects.kubernetes.envoy-gateway-system.envoy-gateway.generated-secrets = _: [ hmacSecret ];

  den.aspects.kubernetes.envoy-gateway-system.envoy-gateway.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      config,
      lib,
      ...
    }:
    let
      namespace = "envoy-gateway-system";
      # Own CA, not cluster-ca: the xDS server trusts any client cert from it and serves private keys.
      caIssuerRef = {
        name = "envoy-gateway-ca";
        kind = "Issuer";
        group = "cert-manager.io";
      };
      privateKey = {
        algorithm = "ECDSA";
        size = 256;
      };

      # OTel semantic-convention names; no time key, the collector uses the CRI timestamp.
      accessLogJson = {
        msg = "%REQ(:METHOD)% %REQ(:AUTHORITY)%%REQ_WITHOUT_QUERY(X-ENVOY-ORIGINAL-PATH?:PATH)% %RESPONSE_CODE%";
        "http.request.method" = "%REQ(:METHOD)%";
        "url.scheme" = "%REQ(:SCHEME)%";
        "server.address" = "%REQ(:AUTHORITY)%";
        "url.path" = "%REQ_WITHOUT_QUERY(X-ENVOY-ORIGINAL-PATH?:PATH)%";
        "http.response.status_code" = "%RESPONSE_CODE%";
        "http.request.body.size" = "%BYTES_RECEIVED%";
        "http.response.body.size" = "%BYTES_SENT%";
        "client.address" = "%DOWNSTREAM_REMOTE_ADDRESS_WITHOUT_PORT%";
        "user_agent.original" = "%REQ(USER-AGENT)%";
        "http.request.header.x-request-id" = "%REQ(X-REQUEST-ID)%";
        "envoy.route.name" = "%ROUTE_NAME%";
        "envoy.upstream.host" = "%UPSTREAM_HOST%";
        "envoy.upstream.cluster" = "%UPSTREAM_CLUSTER%";
        "envoy.response.flags" = "%RESPONSE_FLAGS%";
        "envoy.duration_ms" = "%DURATION%";
      };
      # JSON is valid YAML for the merge.
      envoyAppLogBootstrap = builtins.toJSON {
        application_log_config.log_format.json_format = {
          level = "%l";
          msg = "%j";
          logger = "%n";
          "code.file.path" = "%g";
          "code.line.number" = "%#";
        };
      };

      # Envoy Gateway turns spec.addresses into externalIPs, but copies these annotations onto its Service.
      appsInfrastructureAnnotations = cluster.methods.lbIpamAnnotations "apps-gateway";
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "envoy-gateway-client-traffic-policy";
          chart = charts.envoyproxy.gateway-helm;
          kindFilter = [
            "ClientTrafficPolicy"
            "SecurityPolicy"
            "HTTPRouteFilter"
          ];
        })
      ];

      applications.envoy-gateway = {
        inherit namespace;
        # Not the onepassword store: only the OIDC routes need that Secret.
        flux.dependsOn = [
          "cert-manager"
          "external-secrets"
        ];

        resources.ciliumNetworkPolicies =
          with cluster.methods.netpol;
          let
            proxy = {
              "app.kubernetes.io/name" = "envoy";
            };
          in
          {
            envoy-gateway = mkPolicy { control-plane = "envoy-gateway"; } {
              ingress = [
                (fromPods proxy [ 18000 ])
                (webhookIngress 9443)
              ];
              egress = [ apiserverEgress ];
            };

            envoy-proxy = mkPolicy proxy {
              ingress = [
                # Envoy Gateway remaps privileged listener ports to 10000 + port.
                {
                  fromEntities = [ "world" ];
                  toPorts = tcpUdp [ 10443 ];
                }
                # In-cluster clients of an app's hostname.
                {
                  fromEntities = [ "cluster" ];
                  toPorts = tcpUdp [ 10443 ];
                }
              ];
              egress = [ clusterEgress ];
            };
          };

        helm.releases.envoy-gateway = {
          chart = charts.envoyproxy.gateway-helm;
          values = {
            crds.enabled = true;
            # cainjector fills in the caBundle certgen used to patch in.
            topologyInjector.annotations."cert-manager.io/inject-ca-from" = "${namespace}/envoy-gateway";
            # One replica, no leader election, to cut etcd writes.
            config.envoyGateway.provider.kubernetes.leaderElection.disable = true;
            config.envoyGateway.logging.encoder = "JSON";
            config.envoyGateway.envoyProxy = {
              telemetry.accessLog.settings = [
                {
                  format = {
                    type = "JSON";
                    json = accessLogJson;
                  };
                  sinks = [
                    {
                      type = "File";
                      file.path = "/dev/stdout";
                    }
                  ];
                }
              ];
              bootstrap = {
                type = "Merge";
                value = envoyAppLogBootstrap;
              };
            };
            deployment.envoyGateway.strategy.type = "Recreate";
            deployment.envoyGateway.resources.requests = {
              cpu = "10m";
              memory = "128Mi";
            };
          };

          # certgen can't be disabled, and it never renews what it generates.
          transformer =
            manifests:
            config.nixidy.defaults.helm.transformer manifests
            |> builtins.filter (m: !lib.hasPrefix "envoy-gateway-gateway-helm-certgen" m.metadata.name);
        };

        # Control plane mTLS; both sides pick up a renewed certificate without a restart.
        resources.issuers.envoy-gateway-selfsigned.spec.selfSigned = { };

        # rotationPolicy Never keeps the key, so leaves signed before still verify.
        resources.certificates.envoy-gateway-ca.spec = {
          isCA = true;
          commonName = "envoy-gateway-ca";
          secretName = "envoy-gateway-ca";
          duration = "87600h";
          privateKey = privateKey // {
            rotationPolicy = "Never";
          };
          issuerRef = {
            name = "envoy-gateway-selfsigned";
            kind = "Issuer";
            group = "cert-manager.io";
          };
        };

        resources.issuers.envoy-gateway-ca.spec.ca.secretName = "envoy-gateway-ca";

        # Proxies verify the controller by the envoy-gateway SAN alone.
        resources.certificates.envoy-gateway.spec = {
          secretName = "envoy-gateway";
          dnsNames = [
            "envoy-gateway"
            "envoy-gateway.${namespace}"
            "envoy-gateway.${namespace}.svc"
            "envoy-gateway.${namespace}.svc.cluster.local"
          ];
          inherit privateKey;
          issuerRef = caIssuerRef;
        };

        resources.certificates.envoy.spec = {
          secretName = "envoy";
          dnsNames = [ "*.${namespace}" ];
          inherit privateKey;
          issuerRef = caIssuerRef;
        };

        # OIDC cookie key; a new one would log every user out.
        resources.externalSecrets.${hmacSecret.item}.spec = cluster.methods.mkGeneratedSecret hmacSecret;

        resources.gatewayClasses.envoy.spec.controllerName =
          "gateway.envoyproxy.io/gatewayclass-controller";

        resources.clientTrafficPolicies.apps.spec = {
          targetRefs = [
            {
              group = "gateway.networking.k8s.io";
              kind = "Gateway";
              name = "apps";
            }
          ];
          clientIPDetection.xForwardedFor.numTrustedHops = 1;
          # HTTP/3: Cloudflare's HTTPS record advertises h3, so QUIC-first clients would time out.
          http3 = { };
        };

        resources.gateways.apps.spec = {
          gatewayClassName = "envoy";
          infrastructure = lib.mkIf (appsInfrastructureAnnotations != { }) {
            annotations = appsInfrastructureAnnotations;
          };
          listeners = [
            {
              name = "https";
              protocol = "HTTPS";
              port = 443;
              hostname = "*.${cluster.domain}";
              tls = {
                mode = "Terminate";
                certificateRefs = [
                  {
                    group = "";
                    kind = "Secret";
                    name = "wildcard-tls";
                  }
                ];
              };
              allowedRoutes.namespaces.from = "All";
            }
          ];
        };
      };
    };
}
