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
      tag = "5.0.0.3190@sha256:fe7ae20ae8230a13bf1cc6998cc322fbbc7c58b1fb898bf73e8beda7c98f8843";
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
    };
}
