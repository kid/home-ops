# Plex.
{ config, lib, ... }:
let
  dataDir = "/Library/Application Support/Plex Media Server";
in
{
  # The media players on IotInternet stream through the apps gateway.
  den.aspects.kubernetes.media.plex.firewall =
    { cluster, ... }:
    [
      {
        network = "IotInternet";
        forward =
          map
            (device: {
              action = "accept";
              src_address = config.den.devices.${device}.address;
              dst_address = cluster.networks.loadBalancer.assignments.apps-gateway;
              dst_port = 443;
              protocol = "tcp";
              comment = "Allow ${device} on IotInternet to reach Plex through the apps gateway";
            })
            [
              "coreelec"
              "shield"
            ];
      }
    ];

  den.aspects.kubernetes.media.plex.k8s-manifests =
    { cluster, ... }:
    cluster.methods.mkMediaApp {
      name = "plex";
      servarr = false;
      # renovate: datasource=docker depName=ghcr.io/home-operations/plex
      tag = "1.43.6.11212@sha256:afd4533e19711e14c95f2f39d2fefe73076e4959a130f8bde8bbb048e2ad2821";
      port = 32400;
      probePath = "/identity";
      env = {
        PLEX_ADVERTISE_URL = "https://${cluster.methods.mkAppHostname "plex"}:443";
        # Clients reach it through Envoy, from the pod network.
        PLEX_PREFERENCE_1 = "LanNetworksBandwidth=${
          lib.concatStringsSep "," [
            cluster.networks.pods.cidr
            config.den.fleet.cidrBase
          ]
        }";
        PLEX_PREFERENCE_2 = "TranscoderTempDirectory=/tmp";
        # SSDP discovery can't leave the pod network.
        PLEX_PREFERENCE_3 = "DlnaEnabled=0";
        PLEX_PREFERENCE_4 = "ButlerTaskBackupDatabase=0";
        # Envoy terminates TLS.
        PLEX_PREFERENCE_5 = "customCertificatePath=";
        PLEX_PREFERENCE_6 = "customCertificateKey=";
        PLEX_PREFERENCE_7 = "customCertificateDomain=";
        # Full scans wake tank's disks; the *arrs trigger per-folder scans.
        PLEX_PREFERENCE_8 = "ScheduledLibraryUpdatesEnabled=0";
        # Empty picks the iGPU at /dev/dri.
        PLEX_PREFERENCE_9 = "HardwareDevicePath=";
        # Scheduled tasks read the library: run them while tank's disks spin anyway (UTC).
        PLEX_PREFERENCE_10 = "ButlerStartHour=19";
        PLEX_PREFERENCE_11 = "ButlerEndHour=23";
        # TRaSH's suggestion; the default 40 MB is too small for this library.
        PLEX_PREFERENCE_12 = "DatabaseCacheSize=1024";
        # Its transcoders OOM on this library and restart the pod in a loop every Butler window.
        PLEX_PREFERENCE_13 = "LoudnessAnalysisBehavior=never";
      };
      uid = 100490;
      # Fixed: the library's database refers to these paths.
      hostPaths.library = {
        path = "/tank/library";
        mountPath = "/tank/library";
        readOnly = true;
        # tank/library's child datasets are mounts: without it, one created after the pod started shows up empty.
        mountPropagation = "HostToContainer";
      };
      storage = "40Gi";
      cpuRequest = "1";
      memoryRequest = "384Mi";
      memoryLimit = "4Gi";
      gpu = true;
      # Its clients log in through plex.tv and can't follow an OIDC redirect.
      oidcGroup = null;
      # Direct play streams whole files in one response.
      requestTimeout = "0s";
      backupIgnore = map (p: "${dataDir}/${p}") [
        "Metadata"
        "Media"
        "Cache"
        "Codecs"
        "Drivers"
        "Logs"
        "Crash Reports"
        "Updates"
        "Plug-in Support/Caches"
        "Plug-in Support/Databases/*.db-20*"
        "Plug-in Support/Databases/com.plexapp.dlna.db*"
      ];
    };
}
