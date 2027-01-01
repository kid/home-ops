# Recyclarr: syncs the TRaSH Guides' profiles, custom formats and quality
# sizes into Radarr, radarr-fr, Sonarr, sonarr-fr and animarr every night.
{ lib, ... }:
let
  name = "recyclarr";
  labels."app.kubernetes.io/name" = name;
  # renovate: datasource=docker depName=ghcr.io/recyclarr/recyclarr
  tag = "9.2.0@sha256:943f593c32a28ef808a29e376adee475ec3fd17bfa85289285e3c5c18a4a1d9b";

  apiKeyEnv = instance: "${instance |> lib.replaceStrings [ "-" ] [ "_" ] |> lib.toUpper}_API_KEY";
  instance = instance: port: {
    base_url = "http://${instance}.media.svc.cluster.local:${toString port}";
    # Swapped for the !env_var tag below: the YAML generator can't write tags.
    api_key = apiKeyEnv instance;
    delete_old_custom_formats = true;
    # Otherwise any repack outranks the custom format scores.
    media_management.propers_and_repacks = "do_not_prefer";
  };
  # Every playback direct-plays, so DV Profile 5 stays allowed.
  profile = trashId: {
    trash_id = trashId;
    reset_unmatched_scores.enabled = true;
  };
  # Releases without French audio are rejected, so English-only files get replaced. Scoring VFQ higher causes download loops.
  # Bad dual groups tag non-French dual audio as MULTi (TvR's German DL), which the indexers parse as French.
  frenchDub =
    profileId:
    {
      vff,
      vf2,
      vfq,
      notFrench,
      badDualGroups,
    }:
    [
      {
        trash_ids = [
          notFrench
          badDualGroups
        ];
        assign_scores_to = [
          {
            trash_id = profileId;
            score = -10000;
          }
        ];
      }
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
  # MULTi.VF, unlike MULTi.VO, accepts French-only releases; MULTi still wins through Language: Original + French.
  radarrFrench = "595bb95c6b6970468880069dce23e1d2"; # [French MULTi.VF] UHD Remux (2160p)
  sonarrFrench = "68c8b82ad2b7ea1941fce71eb56421c3"; # [French MULTi.VF] UHD Bluray + WEB (2160p)
  animeRemux = "20e0fc959f1f1704bed501f23bdae76f"; # [Anime] Remux-1080p
  radarrInstance =
    name:
    instance name 7878
    // {
      quality_definition.type = "movie";
      # Not every movie has an IMDb id.
      media_naming = {
        folder = "plex-tmdb";
        movie = {
          rename = true;
          standard = "plex-tmdb";
        };
      };
      custom_format_groups.add = [
        # [HDR Formats] DV Boost
        { trash_id = "1616617ab3a14397a2b2321bcbda44d1"; }
        # [HDR Formats] HDR10+ Boost
        { trash_id = "b29413a7487478fe98228ce79e5689e4"; }
        {
          # [Optional] Miscellaneous
          trash_id = "9337080378236ce4c0b183e35790d2a7";
          # DV (Disk)
          select = [ "f700d29429c023a5734505e77daeaea7" ];
        }
        {
          # [Optional] Movie Versions
          trash_id = "f4f1474b963b24cf983455743aa9906c";
          select_all = true;
        }
      ];
    };
  sonarrNaming = {
    series = "plex-tvdb";
    season = "default";
    episodes = {
      rename = true;
      standard = "default";
      daily = "default";
      anime = "default";
    };
  };
  sonarrFormatGroups = [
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

  recyclarrConfig = {
    radarr = {
      radarr = radarrInstance "radarr" // {
        # Remux 2160p (Combined)
        quality_profiles = [ (profile "d1d310673359205736b4b84acd5ea8c8") ];
      };
      radarr-fr = radarrInstance "radarr-fr" // {
        quality_profiles = [
          # French releases are often 1080p only: the guide's 2160p tiers, then 1080p.
          (
            profile radarrFrench
            // {
              upgrade = {
                allowed = true;
                until_quality = "Remux-2160p";
              };
              qualities = [
                { name = "Remux-2160p"; }
                {
                  name = "Bluray|WEB 2160p";
                  qualities = [
                    "Bluray-2160p"
                    "WEBRip-2160p"
                    "WEBDL-2160p"
                  ];
                }
                { name = "Remux-1080p"; }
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
        custom_formats = frenchDub radarrFrench {
          vff = "404c08fd0bd67f39b4d8e5709319094e";
          vf2 = "29b5f7b1a5f20f64228786c3ab1bdc7d";
          vfq = "b6ace47331a1d3b77942fc18156f6df6";
          notFrench = "533f782474f0819643c2ec0c1eeeb0ac";
          badDualGroups = "b6832f586342ef70d9c128d40c07b872";
        };
      };
    };
    sonarr = {
      sonarr = instance "sonarr" 8989 // {
        quality_definition.type = "series";
        media_naming = sonarrNaming;
        quality_profiles = [
          # Remux 2160p (Combined), plus Bluray-2160p encodes: files in a disallowed quality get replaced.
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
        ];
        custom_format_groups.add = [
          # [Audio] Audio Formats: the guide lists no French profile for it.
          { trash_id = "e9a1944a254e6f8a9da63083f7ae15cb"; }
        ]
        ++ sonarrFormatGroups;
      };
      sonarr-fr = instance "sonarr-fr" 8989 // {
        quality_definition.type = "series";
        media_naming = sonarrNaming;
        quality_profiles = [
          # The guide has no French remux profile for Sonarr.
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
          frenchDub sonarrFrench {
            vff = "2c29a39a4fdfd6d258799bc4c09731b9";
            vf2 = "34789ec3caa819f087e23bbf9999daf7";
            vfq = "7a7f4e4f58bd1058440236d033a90b67";
            notFrench = "322fca6f8f3694acc1401ddb530fd33d";
            badDualGroups = "32b367365729d530ca1c124a0b180c64";
          }
          ++ [
            {
              # FR Remux Tier 01, Remux Tier 01, Remux Tier 02
              trash_ids = [
                "b8e91cc8fb2bd96468fab74730c30d18"
                "9965a052eb87b0d10313b1cea89eb451"
                "8a1d0c3d7497e741736761a1da866a2e"
              ];
              assign_scores_to = [ { trash_id = sonarrFrench; } ];
            }
          ];
        custom_format_groups.add = sonarrFormatGroups;
      };
      animarr = instance "animarr" 8989 // {
        quality_definition.type = "anime";
        media_naming = sonarrNaming;
        quality_profiles = [
          # [Anime] Remux-1080p, plus 2160p ranked above 1080p.
          (
            profile animeRemux
            // {
              name = "[Anime] Remux-2160p";
              upgrade = {
                allowed = true;
                until_quality = "Bluray-2160p Remux";
              };
              qualities = [
                { name = "Bluray-2160p Remux"; }
                { name = "Bluray-2160p"; }
                {
                  name = "WEB 2160p";
                  qualities = [
                    "HDTV-2160p"
                    "WEBRip-2160p"
                    "WEBDL-2160p"
                  ];
                }
                {
                  name = "Bluray 1080p";
                  qualities = [
                    "Bluray-1080p Remux"
                    "Bluray-1080p"
                  ];
                }
                {
                  name = "WEB 1080p";
                  qualities = [
                    "HDTV-1080p"
                    "WEBRip-1080p"
                    "WEBDL-1080p"
                  ];
                }
                { name = "Bluray-720p"; }
                {
                  name = "WEB 720p";
                  qualities = [
                    "HDTV-720p"
                    "WEBRip-720p"
                    "WEBDL-720p"
                  ];
                }
                { name = "Bluray-480p"; }
                {
                  name = "WEB 480p";
                  qualities = [
                    "WEBRip-480p"
                    "WEBDL-480p"
                  ];
                }
                { name = "DVD"; }
                { name = "SDTV"; }
              ];
            }
          )
        ];
        custom_formats = [
          {
            # Anime Dual Audio: 2000 outranks every tier, so the tiers only order dual-audio releases.
            trash_ids = [ "418f50b10f1907201b6cfdf881f467b7" ];
            assign_scores_to = [
              {
                trash_id = animeRemux;
                score = 2000;
              }
            ];
          }
          {
            # Upscaled: most 2160p anime releases are upscales of the 1080p master.
            trash_ids = [ "23297a736ca77c0fc8e70f8edd7ee56c" ];
            assign_scores_to = [
              {
                trash_id = animeRemux;
                score = -10000;
              }
            ];
          }
        ];
      };
    };
  };
  instances = recyclarrConfig.radarr // recyclarrConfig.sonarr |> lib.attrNames;
in
{
  den.aspects.kubernetes.media.recyclarr.k8s-manifests =
    {
      charts,
      cluster,
      config,
      pkgs,
      ...
    }:
    let
      yaml = pkgs.formats.yaml { };
      hostname = cluster.methods.mkAppHostname name;
    in
    {
      applications.envoy-gateway.resources.httpRoutes."${name}-public" =
        cluster.methods.mkGatewayTunnelRoute hostname;

      applications.recyclarr = {
        namespace = "media";
        flux.dependsOn = instances;

        # auth.disabled also drops the API key, so Kanidm and the network policy are the only gates.
        imports = [
          (cluster.methods.mkOidcAuth {
            inherit name hostname;
            httpRouteName = name;
            group = "admins";
          })
        ];

        helm.releases.recyclarr = {
          chart = charts.recyclarr.recyclarr;
          # The chart's connection test can't be disabled otherwise.
          extraOpts = [ "--skip-tests" ];
          # The chart leaves the ServiceMonitor's and PrometheusRule's namespace unset.
          transformer =
            manifests:
            config.nixidy.defaults.helm.transformer manifests
            |> map (
              m:
              if
                lib.elem m.kind [
                  "ServiceMonitor"
                  "PrometheusRule"
                ]
              then
                lib.recursiveUpdate m { metadata.namespace = "media"; }
              else
                m
            );
          values = {
            image.tag = tag;
            auth.disabled = true;
            httpRoute = {
              enabled = true;
              parentRefs = [
                {
                  group = "gateway.networking.k8s.io";
                  kind = "Gateway";
                  name = "apps";
                  namespace = "envoy-gateway-system";
                  sectionName = "https";
                }
              ];
              hostnames = [ hostname ];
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
            # The server migrates its state/ from this volume on first start.
            persistence.state.existingClaim = name;
            serviceMonitor.enabled = true;
            prometheusRule.enabled = true;
            grafanaDashboard = {
              enabled = true;
              grafanaOperator = {
                enabled = true;
                matchLabels.dashboards = "grafana";
                allowCrossNamespaceImport = true;
              };
            };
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
          # delete_old_custom_formats needs its state.
          persistentVolumeClaims.${name}.spec = {
            storageClassName = cluster.storage.replicatedClass;
            accessModes = [ "ReadWriteOncePod" ];
            resources.requests.storage = "1Gi";
          };

          ciliumNetworkPolicies.${name} =
            with cluster.methods.netpol;
            mkPolicy labels {
              ingress = [
                (gatewayIngress 7982)
                (scrapeIngress [ 7983 ])
              ];
              egress = [
                (toPods { } [
                  7878
                  8989
                ])
                (fqdnEgress [ "github.com" ] [ 443 ])
              ];
            };
        };
      };
    };
}
