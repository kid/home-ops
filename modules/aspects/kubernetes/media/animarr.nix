# animarr, the Sonarr instance for anime.
_: {
  den.aspects.kubernetes.media.animarr.generated-secrets = { cluster, ... }: [
    (cluster.methods.mkMediaApiKey "animarr")
  ];

  den.aspects.kubernetes.media.animarr.k8s-manifests =
    { cluster, ... }:
    cluster.methods.mkMediaApp {
      name = "animarr";
      app = "sonarr";
      # renovate: datasource=docker depName=ghcr.io/home-operations/sonarr
      tag = "4.0.20.3012@sha256:1f19eb5e0f421418c1a956bbe01310a0141423afe28bd9a4b1dcb8629ff2bce2";
      port = 8989;
      # 100330: sabnzbd, owner of the downloads.
      uid = 100350;
      supplementalGroups = [ 100330 ];
      # Fixed: its database and sabnzbd's reports refer to these paths.
      hostPaths = {
        library = {
          path = "/tank/library/animes";
          mountPath = "/tank/library/animes";
        };
        downloads = {
          path = "/tank/downloads/sabnzbd";
          mountPath = "/var/lib/sabnzbd/Downloads";
        };
      };
      # An interactive search waits on every indexer, then ranks 1000+ releases: well past Envoy's 15s default.
      requestTimeout = "120s";
    };
}
