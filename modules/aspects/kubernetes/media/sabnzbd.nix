# SABnzbd, the Usenet downloader the *arr apps send grabs to.
_: {
  den.aspects.kubernetes.media.sabnzbd.generated-secrets = { cluster, ... }: [
    (cluster.methods.mkMediaApiKey "sabnzbd")
  ];

  den.aspects.kubernetes.media.sabnzbd.k8s-manifests =
    { cluster, ... }:
    cluster.methods.mkMediaApp {
      name = "sabnzbd";
      servarr = false;
      apiKeyEnv = "SABNZBD__API_KEY";
      # renovate: datasource=docker depName=ghcr.io/home-operations/sabnzbd
      tag = "5.2.0@sha256:1994bfa20c4caa21f37fecc4c8f0939db98ee6d6863b2c9505f92bded022f986";
      port = 8080;
      env = {
        SABNZBD__HOST_WHITELIST_ENTRIES = "sabnzbd.kidibox.net, sabnzbd.media.svc.cluster.local";
      };
      probePath = "/api?mode=version";
      uid = 100330;
      # Fixed: sabnzbd.ini and the *arr apps refer to this path.
      hostPaths.downloads = {
        path = "/tank/downloads/sabnzbd";
        mountPath = "/var/lib/sabnzbd/Downloads";
      };
      egressPorts = [
        80
        443
        563
      ];
      cpuRequest = "200m";
      memoryRequest = "1280Mi";
      memoryLimit = "3Gi";
      # Kanidm is the gate; SABnzbd's own would refuse the forwarded clients.
      args = [
        "--inet_exposure"
        "4"
      ];
    };
}
