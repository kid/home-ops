# Recyclarr: syncs the TRaSH Guides' quality profiles, custom formats and
# quality sizes into Radarr, Sonarr and animarr every night. It adopts
# custom formats that already exist by name; profiles it creates under the
# guide's names, and tracks both by id in its state after that. Since v9 a
# server on its own schedule, from the official chart; run a sync by hand
# with `kubectl -n media exec deploy/recyclarr -- recyclarr sync`.
{ lib, ... }:
let
  name = "recyclarr";
  labels."app.kubernetes.io/name" = name;
  # renovate: datasource=docker depName=ghcr.io/recyclarr/recyclarr
  tag = "9.0.0@sha256:4973d11b18b5ef09fb226f4161eecb16434ff7e6b43c56d50fceb52fb22c66c7";

  # Each instance's API key, from the <instance>-api-key Secret.
  apiKeyEnv = instance: "${lib.toUpper instance}_API_KEY";
  instance = instance: port: {
    base_url = "http://${instance}.media.svc.cluster.local:${toString port}";
    # Swapped for the !env_var tag below: the YAML generator can't write tags.
    api_key = apiKeyEnv instance;
    # Only the ones it synced itself, once dropped from the guide or here.
    delete_old_custom_formats = true;
    # The Repack/Proper custom formats rank them; the apps' own preference
    # would put any repack above the scores.
    media_management.propers_and_repacks = "do_not_prefer";
  };
  # Every playback direct-plays, so DV without an HDR10 fallback (Profile 5)
  # stays allowed: the "DV (w/o HDR fallback)" group is left out.
  profile = trashId: {
    trash_id = trashId;
    # Zero the scores of custom formats it doesn't manage.
    reset_unmatched_scores.enabled = true;
  };
  # A second profile, assigned by hand to the English-original titles that
  # should also carry a French dub: TRaSH's MULTi.VO (original + French,
  # falling back to original only, never French only). Plex's account
  # language keeps English the selected track.
  # Prefer the France dub, the guide's way: VFF and VF2 (VFF + VFQ) at 101,
  # VFQ at -101; anything further invites download loops.
  preferVff =
    profileId:
    {
      vff,
      vf2,
      vfq,
    }:
    [
      {
        trash_ids = [
          vff
          vf2
        ];
        assign_scores_to = [
          {
            trash_id = profileId;
            score = 101;
          }
        ];
      }
      {
        trash_ids = [ vfq ];
        assign_scores_to = [
          {
            trash_id = profileId;
            score = -101;
          }
        ];
      }
    ];
  radarrFrench = "1fef28c8c919f31cd86283b1baf527d4"; # [French MULTi.VO] UHD Remux (2160p)
  sonarrFrench = "6fa7364373e8f06206871d9c20a4fb3e"; # [French MULTi.VO] UHD Bluray + WEB (2160p)
  # TRaSH's Plex naming. Only new imports follow it: existing files and
  # folders keep their names until renamed in the app.
  sonarrNaming = {
    # TVDB, Sonarr's own metadata source, so every series has the id.
    series = "plex-tvdb";
    season = "default";
    episodes = {
      rename = true;
      standard = "default";
      daily = "default";
      anime = "default";
    };
  };

  recyclarrConfig = {
    radarr.radarr = instance "radarr" 7878 // {
      quality_definition.type = "movie";
      # TMDb, Radarr's own metadata source: not every movie has an IMDb id.
      media_naming = {
        folder = "plex-tmdb";
        movie = {
          rename = true;
          standard = "plex-tmdb";
        };
      };
      quality_profiles = [
        # Remux 2160p (Combined)
        (profile "d1d310673359205736b4b84acd5ea8c8")
        (profile radarrFrench)
      ];
      custom_formats = preferVff radarrFrench {
        vff = "404c08fd0bd67f39b4d8e5709319094e";
        vf2 = "29b5f7b1a5f20f64228786c3ab1bdc7d";
        vfq = "b6ace47331a1d3b77942fc18156f6df6";
      };
      # Audio Formats (Atmos first), HDR and Unwanted Formats (BR-DISK) are
      # on by default.
      custom_format_groups.add = [
        # [HDR Formats] DV Boost
        { trash_id = "1616617ab3a14397a2b2321bcbda44d1"; }
        # [HDR Formats] HDR10+ Boost
        { trash_id = "b29413a7487478fe98228ce79e5689e4"; }
        {
          # [Optional] Miscellaneous
          trash_id = "9337080378236ce4c0b183e35790d2a7";
          # DV (Disk): the disc's own DV layer (Profile 7) over WEB hybrids.
          select = [ "f700d29429c023a5734505e77daeaea7" ];
        }
        {
          # [Optional] Movie Versions: IMAX (Enhanced), Hybrid, Criterion,
          # Special Edition, ... None is a group default.
          trash_id = "f4f1474b963b24cf983455743aa9906c";
          select_all = true;
        }
      ];
    };
    sonarr = {
      sonarr = instance "sonarr" 8989 // {
        quality_definition.type = "series";
        media_naming = sonarrNaming;
        quality_profiles = [
          # Remux 2160p (Combined), with Bluray-2160p encodes in the WEB
          # 2160p group. The guide leaves them out, and a file in a quality
          # the profile doesn't allow is replaced by any release it does,
          # WEB 1080p included: that took Friends from UHD Blu-ray to 1080p.
          (
            profile "911df0e05a395c19d8b3efc76a7467c1"
            // {
              upgrade = {
                allowed = true;
                until_quality = "Bluray-2160p Remux";
              };
              qualities = [
                { name = "Bluray-2160p Remux"; }
                {
                  name = "Bluray|WEB 2160p";
                  qualities = [
                    "Bluray-2160p"
                    "WEBRip-2160p"
                    "WEBDL-2160p"
                  ];
                }
                { name = "Bluray-1080p Remux"; }
                {
                  name = "WEB 1080p";
                  qualities = [
                    "WEBRip-1080p"
                    "WEBDL-1080p"
                  ];
                }
              ];
            }
          )
          # The guide has no French remux profile for Sonarr: this is its
          # Bluray + WEB one with Remux-2160p on top, as Radarr's French UHD
          # Remux profile does. French Blu-ray editions carry both dubs.
          (
            profile sonarrFrench
            // {
              upgrade = {
                allowed = true;
                until_quality = "Bluray-2160p Remux";
              };
              qualities = [
                { name = "Bluray-2160p Remux"; }
                {
                  name = "Bluray|WEB 2160p";
                  qualities = [
                    "Bluray-2160p"
                    "WEBRip-2160p"
                    "WEBDL-2160p"
                  ];
                }
                {
                  name = "Bluray|WEB 1080p";
                  qualities = [
                    "Bluray-1080p"
                    "WEBRip-1080p"
                    "WEBDL-1080p"
                  ];
                }
              ];
            }
          )
        ];
        custom_formats =
          preferVff sonarrFrench {
            vff = "2c29a39a4fdfd6d258799bc4c09731b9";
            vf2 = "34789ec3caa819f087e23bbf9999daf7";
            vfq = "7a7f4e4f58bd1058440236d033a90b67";
          }
          ++ [
            {
              # Rank the remuxes, at the guide's scores: FR Remux Tier 01,
              # Remux Tier 01, Remux Tier 02.
              trash_ids = [
                "b8e91cc8fb2bd96468fab74730c30d18"
                "9965a052eb87b0d10313b1cea89eb451"
                "8a1d0c3d7497e741736761a1da866a2e"
              ];
              assign_scores_to = [ { trash_id = sonarrFrench; } ];
            }
          ];
        custom_format_groups.add = [
          # [Audio] Audio Formats: not a default for Sonarr.
          { trash_id = "e9a1944a254e6f8a9da63083f7ae15cb"; }
          # [HDR Formats] DV Boost
          { trash_id = "e0b2774083df4265f25c9e5bc6c80940"; }
          # [HDR Formats] HDR10+ Boost
          { trash_id = "7d366c213e5c23a052b157356fac1921"; }
          {
            # [Optional] Miscellaneous
            trash_id = "f4a0410a1df109a66d6e47dcadcce014";
            # DV (Disk)
            select = [ "ef4963043b0987f8485bc9106f16db38" ];
          }
        ];
      };
      animarr = instance "animarr" 8989 // {
        quality_definition.type = "anime";
        media_naming = sonarrNaming;
        # [Anime] Remux-1080p
        quality_profiles = [ (profile "20e0fc959f1f1704bed501f23bdae76f") ];
      };
    };
  };
  instances = recyclarrConfig.radarr // recyclarrConfig.sonarr |> lib.attrNames;
in
{
  # The server's own API key, which the CLI in the pod sends it. The media
  # apps' format: the server wants at least 32 characters.
  den.aspects.kubernetes.media.recyclarr.generated-secrets =
    { cluster, ... }:
    [ (cluster.methods.mkMediaApiKey name) ];

  den.aspects.kubernetes.media.recyclarr.k8s-manifests =
    {
      charts,
      cluster,
      config,
      pkgs,
      ...
    }:
    let
      apiKey = cluster.methods.mkMediaApiKey name;
      yaml = pkgs.formats.yaml { };
    in
    {
      applications.recyclarr = {
        namespace = "media";
        # The apps create the <instance>-api-key Secrets it reads; the
        # onepassword store, for its own.
        flux.dependsOn = instances ++ [ "external-secrets-config" ];

        helm.releases.recyclarr = {
          chart = charts.recyclarr.recyclarr;
          # The chart's connection test is a Helm test hook, which it can't
          # disable.
          extraOpts = [ "--skip-tests" ];
          # The chart leaves the ServiceMonitor's namespace unset.
          transformer =
            manifests:
            config.nixidy.defaults.helm.transformer manifests
            |> map (
              m: if m.kind == "ServiceMonitor" then lib.recursiveUpdate m { metadata.namespace = "media"; } else m
            );
          values = {
            image.tag = tag;
            apiKey = {
              existingSecret = apiKey.item;
              existingSecretKey = apiKey.field;
            };
            configs.files."recyclarr.yml" =
              yaml.generate "recyclarr.yml" recyclarrConfig
              |> builtins.readFile
              |> lib.replaceStrings (map (i: "api_key: ${apiKeyEnv i}") instances) (
                map (i: "api_key: !env_var ${apiKeyEnv i}") instances
              );
            settings.content =
              yaml.generate "settings.yml" {
                server = {
                  # UTC: the image has no TZ.
                  schedule.cron = "0 5 * * *";
                  # The console's JSON is collected; data is an emptyDir.
                  logging.files = false;
                };
              }
              |> builtins.readFile;
            env =
              instances
              |> map (i: {
                name = apiKeyEnv i;
                valueFrom.secretKeyRef = {
                  name = "${i}-api-key";
                  key = "api-key";
                };
              });
            # The v8 CronJob's volume: the server moves its state/ up to the
            # root on first start, and warns about the files it leaves.
            persistence.state.existingClaim = name;
            serviceMonitor.enabled = true;
            resources = {
              requests = {
                cpu = "50m";
                memory = "256Mi";
              };
              limits.memory = "512Mi";
            };
          };
        };

        resources = {
          externalSecrets.${apiKey.item}.spec = cluster.methods.mkGeneratedSecret apiKey;

          # Its state (what it synced, by id), which delete_old_custom_formats
          # needs.
          persistentVolumeClaims.${name}.spec = {
            storageClassName = cluster.storage.replicatedClass;
            accessModes = [ "ReadWriteOncePod" ];
            resources.requests.storage = "1Gi";
          };

          ciliumNetworkPolicies.${name} =
            with cluster.methods.netpol;
            mkPolicy labels {
              ingress = [ (scrapeIngress [ 7983 ]) ];
              egress = [
                (toPods { } [
                  7878
                  8989
                ])
                # The TRaSH Guides repository.
                (fqdnEgress [ "github.com" ] [ 443 ])
              ];
            };
        };
      };
    };
}
