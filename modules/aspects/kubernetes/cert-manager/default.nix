# cert-manager, so Hubble's mTLS certs don't re-randomize on every render. The
# issuer types come from the chart's CRDs (generators.fromChartCRDModule).
_: {
  den.aspects.kubernetes.cert-manager.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      ...
    }:
    let
      issuerName = if cluster.letsencrypt.staging then "letsencrypt-staging" else "letsencrypt-prod";
      acmeHost =
        if cluster.letsencrypt.staging then
          "acme-staging-v02.api.letsencrypt.org"
        else
          "acme-v02.api.letsencrypt.org";
      acmeServer = "https://${acmeHost}/directory";
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "cert-manager";
          chart = charts.jetstack.cert-manager;
          kindFilter = [
            "Certificate"
            "ClusterIssuer"
            "Issuer"
          ];
          extraOpts = [
            "--set"
            "crds.enabled=true"
          ];
        })
      ];

      applications.cert-manager = {
        namespace = "cert-manager";

        resources.ciliumNetworkPolicies =
          with cluster.methods.netpol;
          let
            app = name: {
              "app.kubernetes.io/name" = name;
              "app.kubernetes.io/instance" = "cert-manager";
            };
          in
          {
            cert-manager = mkPolicy (app "cert-manager") {
              ingress = [ (scrapeIngress [ 9402 ]) ];
              egress = [
                apiserverEgress
                (fqdnEgress
                  [
                    acmeHost
                    "api.cloudflare.com"
                  ]
                  [ 443 ]
                )
                {
                  toEntities = [ "world" ];
                  toPorts = tcpUdp [ 53 ];
                }
              ];
            };
            cert-manager-cainjector = mkPolicy (app "cainjector") {
              ingress = [ (scrapeIngress [ 9402 ]) ];
              egress = [ apiserverEgress ];
            };
            cert-manager-webhook = mkPolicy (app "webhook") {
              ingress = [
                (webhookIngress 10250)
                (scrapeIngress [ 9402 ])
              ];
              egress = [ apiserverEgress ];
            };
          };

        helm.releases.cert-manager = {
          chart = charts.jetstack.cert-manager;
          values = {
            crds.enabled = true;
            replicaCount = 1;
            # No leader election: lease renewals were most of etcd's writes.
            extraArgs = [
              "--leader-elect=false"
              "--logging-format=json"
            ];
            strategy.type = "Recreate";
            cainjector = {
              extraArgs = [
                "--leader-elect=false"
                "--logging-format=json"
              ];
              strategy.type = "Recreate";
            };
            prometheus.servicemonitor.enabled = true;
            resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "192Mi";
            };
            webhook.extraArgs = [ "--logging-format=json" ];
            webhook.resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "128Mi";
            };
            # A post-install Helm hook that only checks the API is up.
            startupapicheck.enabled = false;
            cainjector.resources = {
              requests = {
                cpu = "10m";
                memory = "128Mi";
              };
              limits.memory = "384Mi";
            };
          };
        };
      };

      # Separate so an unissuable certificate never holds up cert-manager's dependents.
      applications.cert-manager-config = {
        namespace = "cert-manager";
        flux.dependsOn = [
          "cert-manager"
          "external-secrets-config"
        ];

        # Off the cluster-ca Secret the k3s node seeds, so a rebuilt cluster keeps
        # the CA its clients pin.
        resources.clusterIssuers.cluster-ca.spec.ca.secretName = "cluster-ca";

        resources.clusterIssuers.${issuerName}.spec.acme = {
          server = acmeServer;
          email = "arnaud.rebts@gmail.com";
          privateKeySecretRef.name = "${issuerName}-account-key";
          solvers = [
            {
              dns01.cloudflare.apiTokenSecretRef = {
                name = "cloudflare-dns-api-token";
                key = "token";
              };
            }
          ];
        };

        # A Gateway reads certificateRefs from its own namespace.
        resources.certificates.wildcard = {
          metadata.namespace = "envoy-gateway-system";
          spec = {
            secretName = "wildcard-tls";
            dnsNames = [
              "*.${cluster.domain}"
              cluster.domain
            ];
            privateKey = {
              algorithm = "ECDSA";
              size = 256;
              rotationPolicy = "Always";
            };
            issuerRef = {
              name = issuerName;
              kind = "ClusterIssuer";
              group = "cert-manager.io";
            };
          };
        };

        resources.externalSecrets.cloudflare-dns-api-token = {
          spec = {
            secretStoreRef = {
              name = "onepassword";
              kind = "ClusterSecretStore";
            };
            target.name = "cloudflare-dns-api-token";
            data = [
              {
                secretKey = "token";
                remoteRef.key = "cloudflare-dns-api-token/credentials/token";
              }
            ];
          };
        };
      };
    };
}
