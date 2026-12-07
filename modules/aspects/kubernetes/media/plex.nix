# Plex, moved from pve1's CT 100, whose config was imported once into the
# kopiur-backed volume.
{ config, lib, ... }:
let
  # Where the image keeps Plex's data, under /config.
  dataDir = "/Library/Application Support/Plex Media Server";
in
{
  # RouterOS access this app needs — see modules/den/quirks/firewall.nix.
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
      # The entrypoint writes these into Preferences.xml at start.
      env = {
        # What plex.tv hands clients to connect to.
        PLEX_ADVERTISE_URL = "https://${cluster.methods.mkAppHostname "plex"}:443";
        # Clients reach it through Envoy, from the pod network; the home
        # networks for anything that passes their address along.
        PLEX_PREFERENCE_1 = "LanNetworksBandwidth=${
          lib.concatStringsSep "," [
            cluster.networks.pods.cidr
            config.den.fleet.cidrBase
          ]
        }";
        # The image defaults to /transcode, which isn't mounted.
        PLEX_PREFERENCE_2 = "TranscoderTempDirectory=/tmp";
        # Its SSDP discovery can't leave the pod network.
        PLEX_PREFERENCE_3 = "DlnaEnabled=0";
        # kopiur backs the databases up.
        PLEX_PREFERENCE_4 = "ButlerTaskBackupDatabase=0";
        # The CT served its own certificate for plex.kidibox.net, from a file
        # the pod doesn't have; Envoy terminates TLS for that name now.
        PLEX_PREFERENCE_5 = "customCertificatePath=";
        PLEX_PREFERENCE_6 = "customCertificateKey=";
        PLEX_PREFERENCE_7 = "customCertificateDomain=";
        # No periodic full scan, which wakes tank's disks: sonarr, animarr
        # and radarr ask Plex to scan each folder they import into.
        PLEX_PREFERENCE_8 = "ScheduledLibraryUpdatesEnabled=0";
        # The CT's iGPU at its own PCI address; empty picks the one at
        # /dev/dri.
        PLEX_PREFERENCE_9 = "HardwareDevicePath=";
        # Scheduled tasks (media analysis, chapter thumbnails, intro and
        # credits detection) read the library: by default 02:00-05:00, when
        # tank's disks are asleep. Server time is UTC; most watching ends
        # 19:00-23:00 UTC, when they're spinning anyway.
        PLEX_PREFERENCE_10 = "ButlerStartHour=19";
        PLEX_PREFERENCE_11 = "ButlerEndHour=23";
      };
      # The CT's uid 490 behind the unprivileged-CT offset, which owns its
      # imported files.
      uid = 100490;
      # The CT's own mount path, which the library's paths in its database
      # refer to. Plex only reads it.
      hostPaths.library = {
        path = "/tank/library";
        mountPath = "/tank/library";
        readOnly = true;
      };
      # Its databases plus ~15G of artwork and chapter images.
      storage = "40Gi";
      cpuRequest = "1";
      memoryRequest = "384Mi";
      memoryLimit = "4Gi";
      gpu = true;
      # Its clients log in through plex.tv and can't follow an OIDC
      # redirect.
      oidcGroup = null;
      # Direct play streams whole files in one response.
      requestTimeout = "0s";
      # Only the databases and preferences go to R2; the rest is
      # re-downloaded or regenerated.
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
