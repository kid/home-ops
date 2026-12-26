# mktxp: RouterOS metrics over API-SSL, with its dashboard and alerts.
{ config, lib, ... }:
let
  name = "mktxp";
  namespace = "monitoring";
  labels."app.kubernetes.io/name" = name;
  port = 49090;
  apiPort = 8729;
  uid = 1000;
  # Answered without scraping the devices.
  probe = {
    path = "/health";
    port = "metrics";
  };
  # renovate: datasource=docker depName=ghcr.io/akpw/mktxp
  tag = "2.2.0@sha256:b849bb3cd25dd29bc7a07f8fe03169af6ec33d8172d5741f07e9478a0fc5102e";
  image = "ghcr.io/akpw/mktxp:${tag}";

  devices = config.den.routerosDevices;
  # The router is reached on its input chain, other devices via its forward chain.
  isRouter = device: device.aspect.routerosInputs ? firewall;

  credentialsSecret = "${name}-credentials";
  credentialsDir = "/etc/mktxp-credentials";
  # mktxp writes missing keys back into its config, so it needs a writable copy.
  configDir = "/etc/mktxp";

  toINI = lib.generators.toINI {
    mkKeyValue = lib.generators.mkKeyValueDefault {
      mkValueString =
        v:
        if lib.isBool v then (if v then "True" else "False") else lib.generators.mkValueStringDefault { } v;
    } " = ";
  };

  # API-SSL certificates are self-signed by each device, so not verified.
  defaults = {
    # mktxp's code defaults a missing `enabled` to False.
    enabled = true;
    port = apiPort;
    use_ssl = true;
    ssl_certificate_verify = false;
    interface_name_format = "combined";
    routerboard = true;
    certificate = true;
    switch_port = true;
    ethernet_stats = true;
    wireless = false;
    wireless_clients = false;
    public_ip = false;
    netwatch = false;
  };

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
      # For the dns-resolver probe's fallback alert (knot-resolver).
      netwatch = (device.aspect.routerosInputs.dns.inputs.dns_resolver or null) != null;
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
  den.aspects.kubernetes.monitoring.mktxp.firewall =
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

  den.aspects.kubernetes.monitoring.mktxp.k8s-manifests =
    { cluster, ... }:
    let
      files = configFiles cluster;
    in
    {
      applications.mktxp = {
        inherit namespace;
        flux.dependsOn = [
          "external-secrets-config"
          "victoria-metrics"
          "grafana-operator"
        ];

        resources = {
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
                  livenessProbe.httpGet = probe;
                  readinessProbe.httpGet = probe;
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
            datasources = [
              {
                inputName = "DS_PROMETHEUS";
                datasourceName = "Prometheus";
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
