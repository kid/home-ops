# Radarr.
_: {
  den.aspects.kubernetes.media.radarr.generated-secrets = { cluster, ... }: [
    (cluster.methods.mkMediaApiKey "radarr")
  ];

  den.aspects.kubernetes.media.radarr.k8s-manifests =
    { cluster, ... }:
    cluster.methods.mkMediaApp {
      name = "radarr";
      # renovate: datasource=docker depName=ghcr.io/home-operations/radarr
      tag = "7.1.1.11035@sha256:413f77b7d1620fab6cf6910f1872d86326d0f18bb6eef9c5c98cdbb497670a2c";
      port = 7878;
      # 100330: sabnzbd, owner of the downloads.
      uid = 100352;
      supplementalGroups = [ 100330 ];
      # Fixed: its database and sabnzbd's reports refer to these paths.
      hostPaths = {
        library = {
          path = "/tank/library/movies";
          mountPath = "/tank/library/movies";
        };
        downloads = {
          path = "/tank/downloads/sabnzbd";
          mountPath = "/var/lib/sabnzbd/Downloads";
        };
      };
      storage = "15Gi";
      memoryRequest = "768Mi";
    };
}
