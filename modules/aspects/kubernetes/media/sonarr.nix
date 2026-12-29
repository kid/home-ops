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
      tag = "4.0.20.3012@sha256:1f19eb5e0f421418c1a956bbe01310a0141423afe28bd9a4b1dcb8629ff2bce2";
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
