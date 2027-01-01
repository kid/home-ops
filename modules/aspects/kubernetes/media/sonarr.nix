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
      tag = "5.0.0.3250@sha256:9a52797ff6fab7948b1b36bb11873d118b48484100d7f8e512f71db742965fcf";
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
      # An interactive search waits on every indexer, then ranks 1000+ releases: well past Envoy's 15s default.
      requestTimeout = "120s";
    };
}
