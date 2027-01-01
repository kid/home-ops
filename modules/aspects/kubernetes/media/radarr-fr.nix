# radarr-fr, the Radarr instance for French audio (MULTi or VF only), in its own
# library so Plex shows each movie with both versions; Radarr keeps the originals.
_: {
  den.aspects.kubernetes.media.radarr-fr.generated-secrets = { cluster, ... }: [
    (cluster.methods.mkMediaApiKey "radarr-fr")
  ];

  den.aspects.kubernetes.media.radarr-fr.k8s-manifests =
    { cluster, ... }:
    cluster.methods.mkMediaApp {
      name = "radarr-fr";
      app = "radarr";
      # renovate: datasource=docker depName=ghcr.io/home-operations/radarr
      tag = "7.2.0.11156@sha256:fdb20f9fc00c36a098ba237c1d21e296e1234c8754ce07d828be164d19040b45";
      port = 7878;
      # 100330: sabnzbd, owner of the downloads.
      uid = 100354;
      supplementalGroups = [ 100330 ];
      # Fixed: its database and sabnzbd's reports refer to these paths.
      hostPaths = {
        library = {
          path = "/tank/library/movies-fr";
          mountPath = "/tank/library/movies-fr";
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
