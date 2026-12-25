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
      tag = "7.1.2.11103@sha256:ea10683a300bada07014f0aced845487aeef8b0956e179b9a183bcfcb7c9ef73";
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
