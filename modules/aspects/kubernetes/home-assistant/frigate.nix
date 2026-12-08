# Frigate NVR. config.yml is overwritten on every start: edit it here, not in the UI.
{ config, lib, ... }:
let
  name = "frigate";
  namespace = "home-assistant";
  labels."app.kubernetes.io/name" = name;
  port = 5000;
  rtspPort = 8554;
  mqttPort = 8883;
  caDir = "/etc/cluster-ca";
  # renovate: datasource=docker depName=ghcr.io/blakeblackshear/frigate
  tag = "0.18.4@sha256:8fb6d291e58e6ace8bf597a88090b54a4227f01f52573f3c7aec421e3de9821b";

  cameras = {
    doorbell = config.den.devices.doorbell.address;
    litters = config.den.devices."litters camera".address;
  };
  cameraPorts = [
    80
    554
  ];

  credEnv = cam: field: "FRIGATE_${lib.toUpper cam}_${field}";

  # Frigate fills {FRIGATE_*} with str.format, so the URL holds no other braces.
  flv =
    cam: stream:
    "ffmpeg:http://${cameras.${cam}}/flv?port=1935&app=bcs&stream=channel0_${stream}.bcs&user={${credEnv cam "USER"}}&password={${credEnv cam "PASSWORD"}}";

  frigateConfig = {
    mqtt = {
      host = "mosquitto.${namespace}.svc";
      port = mqttPort;
      user = name;
      password = "{FRIGATE_MQTT_PASSWORD}";
      tls_ca_certs = "${caDir}/ca.crt";
    };
    detectors.ov = {
      type = "openvino";
      device = "GPU";
    };
    model = {
      width = 300;
      height = 300;
      input_tensor = "nhwc";
      input_pixel_format = "bgr";
      path = "/openvino-model/ssdlite_mobilenet_v2.xml";
      labelmap_path = "/openvino-model/coco_91cl_bkgr.txt";
    };
    detect.enabled = true;
    ffmpeg.hwaccel_args = "preset-vaapi";
    telemetry.stats.intel_gpu_device = "/dev/dri/renderD128";
    record = {
      enabled = true;
      continuous.days = 0;
      motion.days = 0;
      alerts.retain = {
        days = 14;
        mode = "motion";
      };
      detections.retain = {
        days = 14;
        mode = "motion";
      };
    };
    snapshots = {
      enabled = true;
      retain.default = 14;
    };
    go2rtc.streams = lib.concatMapAttrs (cam: _: {
      ${cam} = [ "${flv cam "main"}#video=copy#audio=copy#audio=opus" ];
      "${cam}_sub" = [ (flv cam "ext") ];
    }) cameras;
    cameras =
      lib.recursiveUpdate
        (lib.mapAttrs (cam: _: {
          ffmpeg.inputs = [
            {
              path = "rtsp://127.0.0.1:${toString rtspPort}/${cam}";
              input_args = "preset-rtsp-restream";
              roles = [ "record" ];
            }
            {
              path = "rtsp://127.0.0.1:${toString rtspPort}/${cam}_sub";
              input_args = "preset-rtsp-restream";
              roles = [ "detect" ];
            }
          ];
        }) cameras)
        {
          doorbell =
            let
              laneArea = "0.25,0.42,0.88,0.42,0.88,0.8,0.25,0.8";
            in
            {
              objects.track = [
                "person"
                "car"
              ];
              # `house` and `mailbox` feed the delivery automation.
              zones = {
                everywhere = {
                  coordinates = "0,0,1,0,1,1,0,1";
                  objects = [ "person" ];
                };
                lane = {
                  coordinates = laneArea;
                  objects = [ "car" ];
                  loitering_time = 10;
                };
                street = {
                  coordinates = laneArea;
                  objects = [ "car" ];
                };
                delivery = {
                  # Ends at x 0.25: walkers vanish behind the wall right of it.
                  coordinates = "0.06,0.48,0.25,0.48,0.25,0.76,0.06,0.76";
                  objects = [ "person" ];
                  loitering_time = 3;
                };
                house = {
                  coordinates = "0,0.78,0.24,0.78,0.24,1,0,1";
                  objects = [ "person" ];
                  inertia = 1;
                };
                mailbox = {
                  coordinates = "0.25,0.55,0.36,0.55,0.36,0.7,0.25,0.7";
                  objects = [ "person" ];
                  inertia = 1;
                };
              };
              review = {
                alerts = {
                  labels = [
                    "person"
                    "car"
                  ];
                  required_zones = [
                    "everywhere"
                    "lane"
                  ];
                };
                detections.required_zones = [
                  "everywhere"
                  "street"
                ];
              };
            };
          litters = {
            objects.track = [ "cat" ];
            review.alerts.labels = [ "cat" ];
          };
        };
  };

  occupancy = zone: label: "binary_sensor.${zone}_${label}_occupancy";
  deliveryMessage = "📦 Someone is at the mailbox / carport";
  doorbellPackage = {
    automation = [
      {
        id = "frigate_doorbell_delivery";
        alias = "Doorbell delivery notification";
        description = "Someone stood 3 s at the mailbox / carport opening (delivery) without coming from the house in the last 5 min or with a car stopped in the lane, or someone reached the mailbox within 20 s of a car entering or leaving the street (a postman who pulls up).";
        mode = "single";
        triggers = [
          {
            trigger = "state";
            entity_id = occupancy "delivery" "person";
            to = "on";
            id = "delivery";
          }
          {
            trigger = "state";
            entity_id = occupancy "mailbox" "person";
            to = "on";
            id = "mailbox";
          }
        ];
        conditions = [
          {
            condition = "or";
            conditions = [
              {
                condition = "and";
                conditions = [
                  {
                    condition = "trigger";
                    id = "delivery";
                  }
                  {
                    condition = "template";
                    value_template = "{{ is_state('${occupancy "lane" "car"}', 'on') or (not is_state('${occupancy "house" "person"}', 'on') and now() - states.${occupancy "house" "person"}.last_changed > timedelta(minutes=5)) }}";
                  }
                ];
              }
              {
                condition = "and";
                conditions = [
                  {
                    condition = "trigger";
                    id = "mailbox";
                  }
                  {
                    condition = "template";
                    value_template = "{{ now() - states.${occupancy "street" "car"}.last_changed < timedelta(seconds=20) }}";
                  }
                ];
              }
            ];
          }
        ];
        actions = [
          {
            action = "notify.mobile_app_arnauds_iphone";
            continue_on_error = true;
            data = {
              message = deliveryMessage;
              data = {
                url = "/?more-info-entity-id=camera.doorbell";
                entity_id = "camera.doorbell";
              };
            };
          }
        ]
        ++
          map
            (phone: {
              action = "notify.mobile_app_${phone}";
              continue_on_error = true;
              data = {
                message = deliveryMessage;
                data = {
                  channel = "Doorbell";
                  clickAction = "/?more-info-entity-id=camera.doorbell";
                  image = "/api/camera_proxy/camera.doorbell";
                };
              };
            })
            [
              "titan_2"
              "titan_2_elite"
            ]
        ++ [ { delay = "00:02:00"; } ];
      }
    ];
  };
  doorbellYaml = builtins.toJSON doorbellPackage;
in
{
  den.aspects.kubernetes.home-assistant.frigate.firewall = { cluster, ... }: [
    {
      inherit (cluster) network;
      forward =
        cameras
        |> lib.mapAttrsToList (
          cam: address:
          map (p: {
            action = "accept";
            dst_address = address;
            dst_port = p;
            protocol = "tcp";
            comment = "Allow Frigate on K3s to reach the ${cam} camera on ${toString p}";
          }) cameraPorts
        )
        |> lib.concatLists;
    }
  ];

  # Three dailies are enough for an incremental base; Frigate keeps its own 14 days.
  den.aspects.kubernetes.home-assistant.frigate.app-datasets = { cluster, ... }: [
    (
      cluster.methods.appDataset name
      // {
        properties = {
          recordsize = "1M";
          quota = "200G";
        };
        sanoid = {
          autosnap = true;
          autoprune = true;
          hourly = 0;
          daily = 3;
          monthly = 0;
          yearly = 0;
        };
      }
    )
  ];

  den.aspects.kubernetes.home-assistant.frigate.tofu =
    { cluster, ... }:
    {
      data.onepassword_vault.home_ops.name = "home-ops";
      data.onepassword_vault.home_ops_prd.name = cluster.secrets.onepasswordVault;

      data.onepassword_item.frigate_camera = {
        for_each = "\${toset(${builtins.toJSON (lib.attrNames cameras)})}";
        vault = "\${data.onepassword_vault.home_ops.uuid}";
        title = "reolink-\${each.key}";
      };

      moved =
        lib.attrNames cameras
        |> map (cam: {
          from = "onepassword_item.frigate_camera_${cam}";
          to = "onepassword_item.frigate_camera[\"${cam}\"]";
        });

      resource.onepassword_item.frigate_camera = {
        for_each = "\${toset(${builtins.toJSON (lib.attrNames cameras)})}";
        vault = "\${data.onepassword_vault.home_ops_prd.uuid}";
        title = "reolink-\${each.key}";
        category = "secure_note";
        section = [
          {
            label = "credentials";
            field = [
              {
                label = "username";
                type = "STRING";
                value = "\${data.onepassword_item.frigate_camera[each.key].username}";
              }
              {
                label = "password";
                type = "CONCEALED";
                value = "\${data.onepassword_item.frigate_camera[each.key].password}";
              }
            ];
          }
        ];
      };
    };

  den.aspects.kubernetes.home-assistant.frigate.k8s-manifests =
    { cluster, pkgs, ... }:
    let
      hostname = cluster.methods.mkAppHostname name;
      # Block style: in flow style go2rtc misparses the stream URLs it writes back.
      configYaml = builtins.readFile (
        (pkgs.formats.yaml { }).generate "frigate-config.yml" frigateConfig
      );
    in
    {
      podSecurity.namespaces.${namespace} = "privileged";

      # Still behind the Envoy OIDC below.
      applications.envoy-gateway.resources.httpRoutes."${name}-public" =
        cluster.methods.mkGatewayTunnelRoute hostname;

      applications.home-assistant.resources = {
        configMaps.frigate-homeassistant.data."doorbell.yaml" = doorbellYaml;
        deployments.home-assistant.spec.template = {
          metadata.annotations."checksum/doorbell-package" = builtins.hashString "sha256" doorbellYaml;
          spec = {
            containers.home-assistant.volumeMounts."/config/packages" = {
              name = "packages";
              readOnly = true;
            };
            volumes.packages.projected.sources = [ { configMap.name = "frigate-homeassistant"; } ];
          };
        };
      };

      applications.frigate = {
        inherit namespace;
        flux.dependsOn = [
          "kopiur-config"
          "mosquitto"
          "external-secrets-config"
        ];

        imports = [
          (cluster.methods.mkOidcAuth {
            inherit name hostname;
            httpRouteName = name;
            group = "home";
          })
        ];

        resources =
          cluster.methods.mkKopiurBackup {
            inherit name;
            # Frigate runs as root and owns /config.
            uid = 0;
            storage = "5Gi";
            ignore = [ "/model_cache" ];
          }
          // {
            externalSecrets.frigate-cameras.spec = {
              secretStoreRef = {
                name = "onepassword";
                kind = "ClusterSecretStore";
              };
              target.name = "frigate-cameras";
              data =
                cameras
                |> lib.attrNames
                |> lib.concatMap (
                  cam:
                  map
                    (field: {
                      secretKey = "${cam}-${field}";
                      remoteRef.key = "reolink-${cam}/credentials/${field}";
                    })
                    [
                      "username"
                      "password"
                    ]
                );
            };

            configMaps.${name}.data."config.yml" = configYaml;

            ciliumNetworkPolicies.${name} =
              with cluster.methods.netpol;
              mkPolicy labels {
                ingress = [
                  (gatewayIngress port)
                  (fromPods { "app.kubernetes.io/name" = "home-assistant"; } [
                    port
                    rtspPort
                  ])
                ];
                egress = [
                  (toPods { "app.kubernetes.io/name" = "mosquitto"; } [ mqttPort ])
                  {
                    toCIDR = cameras |> lib.attrValues |> map (a: "${a}/32");
                    toPorts = tcp cameraPorts;
                  }
                ];
              };

            deployments.${name}.spec = {
              strategy.type = "Recreate";
              selector.matchLabels = labels;
              template = {
                metadata = {
                  inherit labels;
                  annotations."checksum/config" = builtins.hashString "sha256" configYaml;
                };
                spec = {
                  automountServiceAccountToken = false;
                  # The image's s6-overlay and nginx run as root.
                  securityContext.seccompProfile.type = "RuntimeDefault";
                  # Frigate rewrites its config, so it can't be the read-only ConfigMap mount.
                  initContainers.config = {
                    image = "ghcr.io/blakeblackshear/frigate:${tag}";
                    command = [
                      "cp"
                      "/etc/frigate/config.yml"
                      "/config/config.yml"
                    ];
                    volumeMounts = {
                      "/etc/frigate".name = "frigate-config";
                      "/config".name = "config";
                    };
                  };
                  containers.${name} = {
                    image = "ghcr.io/blakeblackshear/frigate:${tag}";
                    env = {
                      FRIGATE_MQTT_PASSWORD.valueFrom.secretKeyRef = {
                        name = "mosquitto-${name}";
                        key = "password";
                      };
                    }
                    // lib.concatMapAttrs (cam: _: {
                      ${credEnv cam "USER"}.valueFrom.secretKeyRef = {
                        name = "frigate-cameras";
                        key = "${cam}-username";
                      };
                      ${credEnv cam "PASSWORD"}.valueFrom.secretKeyRef = {
                        name = "frigate-cameras";
                        key = "${cam}-password";
                      };
                    }) cameras;
                    ports = {
                      http.containerPort = port;
                      rtsp.containerPort = rtspPort;
                    };
                    # OpenVINO compiles the model for the GPU on first start.
                    startupProbe = {
                      httpGet = {
                        path = "/api/version";
                        port = "http";
                      };
                      periodSeconds = 10;
                      failureThreshold = 60;
                    };
                    livenessProbe.httpGet = {
                      path = "/api/version";
                      port = "http";
                    };
                    # intel_gpu_top's perf_event_open needs it.
                    securityContext.capabilities.add = [ "PERFMON" ];
                    resources = {
                      requests = {
                        cpu = "500m";
                        memory = "2Gi";
                      };
                      limits = {
                        memory = "4Gi";
                        # Its share of the iGPU, which also pins it to k3s-prd-0.
                        "devic.es/intel-gpu" = 1;
                      };
                    };
                    volumeMounts = {
                      "/config".name = "config";
                      "/media/frigate".name = "media";
                      ${caDir}.name = "cluster-ca";
                      "/dev/shm".name = "shm";
                      "/tmp/cache".name = "cache";
                    };
                  };
                  volumes = {
                    config.persistentVolumeClaim.claimName = name;
                    frigate-config.configMap.name = name;
                    media.hostPath = {
                      inherit (cluster.methods.appDataset name) path;
                      type = "Directory";
                    };
                    cluster-ca.configMap.name = "cluster-ca";
                    shm.emptyDir = {
                      medium = "Memory";
                      sizeLimit = "256Mi";
                    };
                    cache.emptyDir = {
                      medium = "Memory";
                      sizeLimit = "1Gi";
                    };
                  };
                };
              };
            };

            services.${name}.spec = {
              selector = labels;
              ports = {
                http = {
                  inherit port;
                  targetPort = "http";
                };
                rtsp = {
                  port = rtspPort;
                  targetPort = "rtsp";
                };
              };
            };

            httpRoutes.${name}.spec = {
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
              rules = [
                {
                  backendRefs = [ { inherit name port; } ];
                  # Live view and exports outlast Envoy's 15s default.
                  timeouts.request = "0s";
                }
              ];
            };
          };
      };
    };
}
