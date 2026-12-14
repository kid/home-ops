# Sonarr.
_: {
  den.aspects.kubernetes.media.sonarr.generated-secrets = { cluster, ... }: [
    (cluster.methods.mkMediaApiKey "sonarr")
  ];

  den.aspects.kubernetes.media.sonarr.k8s-manifests =
    { cluster, ... }:
    cluster.methods.mkMediaApp {
      name = "sonarr";
      # renovate: datasource=docker depName=ghcr.io/home-operations/sonarr
      tag = "5.0.0.3119@sha256:921745682cc184349373b740a146596adb6289e3a17377cdacccebaa49f8eab0";
      port = 8989;
      # 100330: sabnzbd, owner of the downloads.
      uid = 100351;
      supplementalGroups = [ 100330 ];
      # Fixed: its database and sabnzbd's reports refer to these paths.
      hostPaths = {
        library = {
          path = "/tank/library/series";
          mountPath = "/tank/library/series";
        };
        downloads = {
          path = "/tank/downloads/sabnzbd";
          mountPath = "/var/lib/sabnzbd/Downloads";
        };
      };
      storage = "2Gi";
      memoryRequest = "512Mi";
    };
}
