_: {
  den.aspects.kubernetes.external-secrets.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      ...
    }:
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "external-secrets";
          chart = charts.external-secrets.external-secrets;
          kindFilter = [
            "ClusterSecretStore"
            "ExternalSecret"
          ];
        })
      ];

      applications.external-secrets = {
        namespace = "external-secrets";

        resources.ciliumNetworkPolicies =
          with cluster.methods.netpol;
          let
            app = name: { "app.kubernetes.io/name" = name; };
          in
          {
            external-secrets = mkPolicy (app "external-secrets") {
              ingress = [ (scrapeIngress [ 8080 ]) ];
              egress = [
                apiserverEgress
                (worldEgress [ 443 ])
              ];
            };
            external-secrets-webhook = mkPolicy (app "external-secrets-webhook") {
              ingress = [
                (webhookIngress 10250)
                (scrapeIngress [ 8080 ])
              ];
              egress = [ apiserverEgress ];
            };
            external-secrets-cert-controller = mkPolicy (app "external-secrets-cert-controller") {
              ingress = [ (scrapeIngress [ 8080 ]) ];
              egress = [ apiserverEgress ];
            };
          };

        helm.releases.external-secrets = {
          chart = charts.external-secrets.external-secrets;
          values = {
            serviceMonitor = {
              enabled = true;
              # nixidy renders offline, so skipIfMissing would never render it.
              renderMode = "alwaysRender";
            };
            resources = {
              requests = {
                cpu = "20m";
                memory = "192Mi";
              };
              limits.memory = "768Mi";
            };
            # Otherwise the Go GC ignores the cgroup limit and startup gets OOMKilled.
            extraEnv = [
              {
                name = "GOMEMLIMIT";
                valueFrom.resourceFieldRef.resource = "limits.memory";
              }
            ];
            webhook.resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "192Mi";
            };
            certController.resources = {
              requests = {
                cpu = "10m";
                memory = "128Mi";
              };
              limits.memory = "256Mi";
            };
          };
        };
      };

      # Separate from the controller: its webhook must serve before the store is applied.
      applications.external-secrets-config = {
        namespace = "external-secrets";
        flux.dependsOn = [ "external-secrets" ];

        resources.clusterSecretStores.onepassword.spec.provider.onepasswordSDK = {
          vault = cluster.secrets.onepasswordVault;
          auth.serviceAccountSecretRef = {
            name = "onepassword-service-account-token";
            namespace = "external-secrets";
            key = "token";
          };
          # The account is capped at 1,000 requests per 24h: serve refreshes from memory.
          cache.ttl = "24h";
        };
      };
    };
}
