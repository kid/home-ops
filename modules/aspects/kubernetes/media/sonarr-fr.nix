# sonarr-fr, the Sonarr instance for French audio (MULTi or VF only), in its own
# library so Plex shows each episode with both versions; Sonarr keeps the originals.
_: {
  den.aspects.kubernetes.media.sonarr-fr.generated-secrets = { cluster, ... }: [
    (cluster.methods.mkMediaApiKey "sonarr-fr")
  ];

  den.aspects.kubernetes.media.sonarr-fr.k8s-manifests =
    { cluster, ... }:
    cluster.methods.mkMediaApp {
      name = "sonarr-fr";
      app = "sonarr";
      # renovate: datasource=docker depName=ghcr.io/home-operations/sonarr
      tag = "4.0.20.3012@sha256:1f19eb5e0f421418c1a956bbe01310a0141423afe28bd9a4b1dcb8629ff2bce2";
      port = 8989;
      # 100330: sabnzbd, owner of the downloads.
      uid = 100353;
      supplementalGroups = [ 100330 ];
      # Fixed: its database and sabnzbd's reports refer to these paths.
      hostPaths = {
        library = {
          path = "/tank/library/series-fr";
          mountPath = "/tank/library/series-fr";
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
