# mktxp: the RouterOS devices' metrics, read over their API-SSL service, plus
# its Grafana dashboard and alerts. Its read-only user on each device, and the
# mktxp-<device> 1Password item holding that user's password, come from the
# device's own stack (routeros/base.nix).
{ config, lib, ... }:
let
  name = "mktxp";
  namespace = "monitoring";
  labels."app.kubernetes.io/name" = name;
  port = 49090;
  apiPort = 8729;
  # The image's mktxp user.
  uid = 1000;
  # renovate: datasource=docker depName=ghcr.io/akpw/mktxp
  tag = "2.1.1@sha256:d041c929d704a47ebf58990950516a5fb5984733bbcfb38010315d02edfa7100";
  image = "ghcr.io/akpw/mktxp:${tag}";

  devices = config.den.routerosDevices;
  # The device with the firewall routes the cluster's network: the exporter
  # reaches it on its input chain, every other device through its forward chain.
  isRouter = device: device.aspect.routerosInputs ? firewall;

  credentialsSecret = "${name}-credentials";
  credentialsDir = "/etc/mktxp-credentials";
  # mktxp writes the keys it's missing, with their defaults, back into its
  # config files on startup, so they're copied from the ConfigMap into a
  # writable directory.
  configDir = "/etc/mktxp";

  toINI = lib.generators.toINI {
    mkKeyValue = lib.generators.mkKeyValueDefault {
      mkValueString =
        v:
        if lib.isBool v then (if v then "True" else "False") else lib.generators.mkValueStringDefault { } v;
    } " = ";
  };

  # Collectors every device gets, on top of mktxp's defaults (health,
  # interfaces, PoE, routes, ...). API-SSL's certificate isn't verified: each
  # device signs its own with its local-root-cert, as for the tofu provider.
  defaults = {
    # Unlike its shipped template, mktxp's code defaults a missing
    # `enabled` to False.
    enabled = true;
    port = apiPort;
    use_ssl = true;
    ssl_certificate_verify = false;
    interface_name_format = "combined";
    routerboard = true;
    certificate = true;
    switch_port = true;
    # wifi clients come through capsman; nothing uses the legacy wireless
    # package, /ip cloud or netwatch.
    wireless = false;
    wireless_clients = false;
    public_ip = false;
    netwatch = false;
  };

  # Collectors for what the device's stack configures.
  routerSection =
    cluster: device:
    let
      has = stack: device.aspect.routerosInputs ? ${stack};
      dhcp = (device.aspect.routerosInputs.base.inputs.dhcp_servers or { }) != { };
    in
    {
      hostname = device.routerosEndpoint;
      credentials_file = "${credentialsDir}/${device.name}.yaml";
      inherit dhcp;
      dhcp_lease = dhcp;
      capsman = has "capsman";
      capsman_clients = has "capsman";
      firewall = has "firewall";
      connections = has "firewall";
      queue = has "qos";
      wireguard_peers = has "wireguard";
      dns = has "dns";
      bgp = lib.any (peer: peer.name == device.name) cluster.bgp.peers;
    };

  configFiles = cluster: {
    "_mktxp.conf" = toINI {
      MKTXP = {
        fetch_routers_in_parallel = true;
        enable_probe = false;
        # Read before every write-back: without it, each one fails.
        verbose_mode = false;
      };
    };
    "mktxp.conf" = toINI ({ default = defaults; } // lib.mapAttrs (_: routerSection cluster) devices);
  };

  securityContext = {
    allowPrivilegeEscalation = false;
    readOnlyRootFilesystem = true;
    capabilities.drop = [ "ALL" ];
  };
in
{
  # RouterOS access the exporter needs — see modules/den/quirks/firewall.nix.
  den.aspects.kubernetes.mktxp.firewall =
    { cluster, ... }:
    [
      {
        inherit (cluster) network;
        input =
          devices
          |> lib.filterAttrs (_: isRouter)
          |> lib.mapAttrsToList (
            device: d: {
              action = "accept";
              dst_address = d.routerosEndpoint;
              dst_port = apiPort;
              protocol = "tcp";
              comment = "Allow access to ${device} from K3s for mktxp";
            }
          );
        forward =
          devices
          |> lib.filterAttrs (_: d: !isRouter d)
          |> lib.mapAttrsToList (
            device: d: {
              action = "accept";
              dst_address = d.routerosEndpoint;
              dst_port = apiPort;
              protocol = "tcp";
              comment = "Allow access to ${device} from K3s for mktxp";
            }
          );
      }
    ];

  den.aspects.kubernetes.mktxp.k8s-manifests =
    { cluster, ... }:
    let
      files = configFiles cluster;
    in
    {
      applications.mktxp = {
        inherit namespace;
        flux.dependsOn = [
          # The onepassword store, for the devices' credentials.
          "external-secrets-config"
          # The VMServiceScrape and VMRule CRDs.
          "victoria-metrics"
          # The GrafanaDashboard CRD.
          "grafana-operator"
        ];

        resources = {
          # One credentials file per device, in the YAML credentials_file reads.
          externalSecrets.${credentialsSecret}.spec = {
            secretStoreRef = {
              name = "onepassword";
              kind = "ClusterSecretStore";
            };
            target = {
              name = credentialsSecret;
              template.data = lib.mapAttrs' (
                device: _:
                lib.nameValuePair "${device}.yaml" ''
                  username: "{{ .${device}_username }}"
                  password: "{{ .${device}_password }}"
                ''
              ) devices;
            };
            data =
              lib.attrNames devices
              |> lib.concatMap (
                device:
                map
                  (field: {
                    secretKey = "${device}_${field}";
                    remoteRef.key = "mktxp-${device}/credentials/${field}";
                  })
                  [
                    "username"
                    "password"
                  ]
              );
          };

          configMaps.${name}.data = files;

          ciliumNetworkPolicies.${name} =
            with cluster.methods.netpol;
            mkPolicy labels {
              ingress = [ (scrapeIngress [ port ]) ];
              egress = [
                {
                  toCIDR = devices |> lib.attrValues |> map (d: "${d.routerosEndpoint}/32");
                  toPorts = tcp [ apiPort ];
                }
              ];
            };

          deployments.${name}.spec = {
            strategy.type = "Recreate";
            selector.matchLabels = labels;
            template = {
              metadata = {
                inherit labels;
                # The config is only copied at startup.
                annotations."checksum/config" = files |> builtins.toJSON |> builtins.hashString "sha256";
              };
              spec = {
                automountServiceAccountToken = false;
                securityContext = {
                  runAsNonRoot = true;
                  runAsUser = uid;
                  runAsGroup = uid;
                  fsGroup = uid;
                  seccompProfile.type = "RuntimeDefault";
                };
                initContainers.config = {
                  inherit image securityContext;
                  command = [
                    "sh"
                    "-c"
                    "cp /config/*.conf ${configDir}/"
                  ];
                  volumeMounts = {
                    "/config".name = "config";
                    ${configDir}.name = "config-dir";
                  };
                };
                containers.${name} = {
                  inherit image securityContext;
                  command = [
                    "mktxp"
                    "--cfg-dir"
                    configDir
                    "export"
                  ];
                  ports.metrics.containerPort = port;
                  resources = {
                    requests = {
                      cpu = "20m";
                      memory = "96Mi";
                    };
                    limits.memory = "256Mi";
                  };
                  volumeMounts = {
                    ${configDir}.name = "config-dir";
                    ${credentialsDir}.name = "credentials";
                    "/tmp".name = "tmp";
                  };
                };
                volumes = {
                  config.configMap.name = name;
                  config-dir.emptyDir = { };
                  credentials.secret.secretName = credentialsSecret;
                  tmp.emptyDir = { };
                };
              };
            };
          };

          # Labelled: the VMServiceScrape selects Services, not pods.
          services.${name} = {
            metadata = { inherit labels; };
            spec = {
              selector = labels;
              ports.metrics = {
                inherit port;
                targetPort = "metrics";
              };
            };
          };

          # mktxp reads the devices on every scrape.
          vmServiceScrapes.${name}.spec = {
            selector.matchLabels = labels;
            endpoints = [
              {
                port = "metrics";
                interval = "30s";
                scrapeTimeout = "25s";
              }
            ];
          };

          grafanaDashboards.mikrotik.spec = {
            instanceSelector.matchLabels.dashboards = "grafana";
            grafanaCom = {
              id = 13679;
              revision = 32;
            };
            # The dashboard refers to datasources by uid, so the input maps to
            # the uid of the prometheus-type datasource (named "Prometheus"),
            # whatever the field's name says.
            datasources = [
              {
                inputName = "DS_PROMETHEUS";
                datasourceName = "VictoriaMetrics";
              }
            ];
          };

          vmRules.${name}.spec.groups = [
            {
              inherit name;
              rules =
                lib.mapAttrsToList (device: _: {
                  alert = "MikrotikDeviceDown";
                  expr = ''absent_over_time(mktxp_system_uptime{routerboard_name="${device}"}[5m])'';
                  labels = {
                    severity = "critical";
                    routerboard_name = device;
                  };
                  annotations.summary = "mktxp has had no metrics from ${device} for 5 minutes";
                }) devices
                ++ [
                  {
                    alert = "MikrotikHighCpu";
                    expr = "mktxp_system_cpu_load > 80";
                    for = "15m";
                    labels.severity = "warning";
                    annotations.summary = "{{ $labels.routerboard_name }}'s CPU has been above 80% for 15 minutes";
                  }
                  {
                    alert = "MikrotikHighTemperature";
                    expr = ''max by (routerboard_name) ({__name__=~"mktxp_system_(cpu|switch|routerboard|board)_temperature.*"}) > 75'';
                    for = "10m";
                    labels.severity = "warning";
                    annotations.summary = "{{ $labels.routerboard_name }} has been above 75°C for 10 minutes";
                  }
                  {
                    alert = "MikrotikBgpSessionDown";
                    expr = "mktxp_bgp_established == 0";
                    for = "5m";
                    labels.severity = "critical";
                    annotations.summary = "{{ $labels.routerboard_name }}'s BGP session {{ $labels.name }} is down: the cluster's LoadBalancer IPs aren't routed";
                  }
                ];
            }
          ];
        };
      };
    };
}
