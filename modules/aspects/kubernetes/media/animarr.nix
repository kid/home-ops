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
      tag = "5.0.0.3250@sha256:9a52797ff6fab7948b1b36bb11873d118b48484100d7f8e512f71db742965fcf";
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
