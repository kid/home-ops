# GitHub push webhook for Flux's root GitRepository. The Receiver serves
# /hook/sha256(token + name + namespace), so tofu computes the URL itself.
_:
let
  receiverName = "github";
  namespace = "flux-system";
  tokenSecret = "github-webhook-token";
  tokenItem = "flux-github-webhook";
  hostname = cluster: cluster.methods.mkAppHostname "flux-webhook";
in
{
  den.aspects.kubernetes.flux-system.flux.webhook = {
    k8s-manifests =
      {
        cluster,
        generators,
        pkgs,
        ...
      }:
      {
        nixidy.applicationImports = [
          (generators.fromCRDModule {
            name = "flux-notification";
            src = pkgs.fetchFromGitHub {
              owner = "fluxcd";
              repo = "notification-controller";
              # renovate: datasource=github-releases depName=fluxcd/notification-controller
              rev = "v1.10.2";
              hash = "sha256-4pUk7tNLE6Bp5dj+9qzY1rk9SsPHKSOr394c3W1oUO0=";
            };
            crdFiles = [ "config/crd/bases/notification.toolkit.fluxcd.io_receivers.yaml" ];
            kindFilter = [ "Receiver" ];
          })
        ];

        # The Receiver CRD only exists once the FluxInstance installed notification-controller.
        applications.flux-webhook = {
          inherit namespace;
          flux.dependsOn = [
            "flux-operator"
            "external-secrets-config"
          ];

          resources.externalSecrets.${tokenSecret}.spec = {
            secretStoreRef = {
              name = "onepassword";
              kind = "ClusterSecretStore";
            };
            target.name = tokenSecret;
            data = [
              {
                secretKey = "token";
                remoteRef.key = "${tokenItem}/credentials/token";
              }
            ];
          };

          resources.receivers.${receiverName}.spec = {
            type = "github";
            events = [
              "ping"
              "push"
            ];
            secretRef.name = tokenSecret;
            resources = [
              {
                apiVersion = "source.toolkit.fluxcd.io/v1";
                kind = "GitRepository";
                name = "flux-system";
              }
            ];
          };

          resources.httpRoutes.flux-webhook.spec = {
            parentRefs = [
              {
                group = "gateway.networking.k8s.io";
                kind = "Gateway";
                name = "apps";
                namespace = "envoy-gateway-system";
                sectionName = "https";
              }
            ];
            hostnames = [ (hostname cluster) ];
            rules = [
              {
                matches = [
                  {
                    path = {
                      type = "PathPrefix";
                      value = "/hook/";
                    };
                  }
                ];
                backendRefs = [
                  {
                    group = "";
                    kind = "Service";
                    name = "webhook-receiver";
                    port = 80;
                    weight = 1;
                  }
                ];
              }
            ];
          };
        };

        # Through the apps Gateway, so Envoy logs GitHub's deliveries like any other request.
        applications.envoy-gateway.resources.httpRoutes.flux-webhook-public =
          cluster.methods.mkGatewayTunnelRoute (hostname cluster);
      };

    tofu =
      { cluster, ... }:
      let
        match = builtins.match "https://github\\.com/([^/]+)/([^.]+)\\.git" cluster.nixidy.repository;
      in
      {
        data.onepassword_vault.home_ops_prd.name = cluster.secrets.onepasswordVault;

        # No token set: falls back to `gh auth token` on the machine running apply.
        provider.github.default.owner = builtins.elemAt match 0;

        resource.random_password.flux_webhook_token = {
          length = 40;
          special = false;
        };

        resource.onepassword_item.flux_webhook_token = {
          vault = "\${data.onepassword_vault.home_ops_prd.uuid}";
          title = tokenItem;
          category = "secure_note";
          section = [
            {
              label = "credentials";
              field = [
                {
                  label = "token";
                  type = "CONCEALED";
                  value = "\${random_password.flux_webhook_token.result}";
                }
              ];
            }
          ];
        };

        resource.github_repository_webhook.flux = {
          repository = builtins.elemAt match 1;
          configuration = {
            url = ''https://${hostname cluster}/hook/''${sha256("''${random_password.flux_webhook_token.result}${receiverName}${namespace}")}'';
            content_type = "json";
            secret = "\${random_password.flux_webhook_token.result}";
            insecure_ssl = false;
          };
          active = true;
          events = [ "push" ];
        };
      };
  };
}
