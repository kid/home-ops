# Unpackerr: extracts archives SABnzbd left packed so the *arr apps can import them.
{ lib, ... }:
let
  name = "unpackerr";
  labels."app.kubernetes.io/name" = name;
  # SABnzbd's uid, which owns the downloads; the *arr apps share its group.
  uid = 100330;
  downloads = "/var/lib/sabnzbd/Downloads";
  # renovate: datasource=docker depName=ghcr.io/unpackerr/unpackerr
  tag = "v1.1.1@sha256:37cb1b91844cc3a4d07972855e203a772cff7a82d840d9ac2584e841f09f6713";

  apps = {
    SONARR_0 = {
      instance = "sonarr";
      port = 8989;
    };
    SONARR_1 = {
      instance = "animarr";
      port = 8989;
    };
    SONARR_2 = {
      instance = "sonarr-fr";
      port = 8989;
    };
    RADARR_0 = {
      instance = "radarr";
      port = 7878;
    };
    RADARR_1 = {
      instance = "radarr-fr";
      port = 7878;
    };
  };
in
{
  den.aspects.kubernetes.media.unpackerr.k8s-manifests =
    { cluster, ... }:
    {
      applications.unpackerr = {
        namespace = "media";
        flux.dependsOn = apps |> lib.mapAttrsToList (_: a: a.instance);

        imports = [
          {
            resources = cluster.methods.mkHostPathClaim {
              namespace = "media";
              name = "${name}-downloads";
              path = "/tank/downloads/sabnzbd";
            };
          }
        ];

        resources = {
          ciliumNetworkPolicies.${name} =
            with cluster.methods.netpol;
            mkPolicy labels {
              egress = [
                (toPods { } (apps |> lib.mapAttrsToList (_: a: a.port) |> lib.unique))
              ];
            };

          deployments.${name}.spec = {
            replicas = 1;
            strategy.type = "Recreate";
            selector.matchLabels = labels;
            template = {
              metadata = { inherit labels; };
              spec = {
                automountServiceAccountToken = false;
                securityContext = {
                  runAsNonRoot = true;
                  runAsUser = uid;
                  runAsGroup = uid;
                  seccompProfile.type = "RuntimeDefault";
                };
                containers.${name} = {
                  image = "ghcr.io/unpackerr/unpackerr:${tag}";
                  env =
                    lib.mapAttrs (_: value: { inherit value; }) (
                      {
                        # Group-writable so the *arr apps can move and delete it.
                        UN_FILE_MODE = "0664";
                        UN_DIR_MODE = "0775";
                      }
                      // lib.concatMapAttrs (prefix: a: {
                        "UN_${prefix}_NAME" = a.instance;
                        "UN_${prefix}_URL" = "http://${a.instance}.media.svc.cluster.local:${toString a.port}";
                        "UN_${prefix}_PATHS_0" = downloads;
                        # Defaults to torrent only.
                        "UN_${prefix}_PROTOCOLS" = "usenet,UsenetDownloadProtocol";
                      }) apps
                    )
                    // lib.mapAttrs' (
                      prefix: a:
                      lib.nameValuePair "UN_${prefix}_API_KEY" {
                        valueFrom.secretKeyRef = {
                          name = "${a.instance}-api-key";
                          key = "api-key";
                        };
                      }
                    ) apps;
                  securityContext = {
                    allowPrivilegeEscalation = false;
                    readOnlyRootFilesystem = true;
                    capabilities.drop = [ "ALL" ];
                  };
                  resources = {
                    requests = {
                      cpu = "10m";
                      memory = "64Mi";
                    };
                    limits.memory = "512Mi";
                  };
                  volumeMounts = {
                    ${downloads}.name = "downloads";
                    "/tmp".name = "tmp";
                  };
                };
                volumes = {
                  downloads.persistentVolumeClaim.claimName = "${name}-downloads";
                  tmp.emptyDir = { };
                };
              };
            };
          };
        };
      };
    };
}
