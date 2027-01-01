# The shape every media app shares: a Deployment on a kopiur-backed config
# volume, behind Kanidm, with claims on k3s-prd-0's tank pool.
{ lib, ... }:
let
  # Pod Security Admission refuses hostPath volumes but allows claims.
  mkHostPathClaim =
    {
      namespace,
      name,
      path,
    }:
    let
      volumeName = "${namespace}-${name}";
      accessModes = [ "ReadWriteOnce" ];
      storage = "1Gi";
    in
    {
      persistentVolumes.${volumeName}.spec = {
        inherit accessModes;
        capacity = { inherit storage; };
        persistentVolumeReclaimPolicy = "Retain";
        storageClassName = "";
        claimRef = { inherit namespace name; };
        hostPath = {
          inherit path;
          type = "Directory";
        };
        # The paths are on tank, which only k3s-prd-0 has.
        nodeAffinity.required.nodeSelectorTerms = [
          {
            matchExpressions = [
              {
                key = "kubernetes.io/hostname";
                operator = "In";
                values = [ "k3s-prd-0" ];
              }
            ];
          }
        ];
      };
      persistentVolumeClaims.${name}.spec = {
        inherit accessModes volumeName;
        storageClassName = "";
        resources.requests = { inherit storage; };
      };
    };

  # Matches the format of the keys already in use.
  mkMediaApiKey = name: {
    item = "${name}-api-key";
    field = "api-key";
    length = 32;
    upper = false;
    special = false;
    min_numeric = 10;
  };

  mkMediaApp =
    methods:
    {
      name,
      app ? name,
      servarr ? true,
      env ? { },
      probePath ? "/ping",
      tag,
      port,
      uid,
      supplementalGroups ? [ ],
      # <volume> = { path; mountPath; readOnly ? false; mountPropagation ? <unset>; }, each the claim <name>-<volume>.
      hostPaths ? { },
      storage ? "1Gi",
      egressPorts ? [
        80
        443
      ],
      cpuRequest ? "50m",
      memoryRequest ? "256Mi",
      memoryLimit ? "1Gi",
      backupIgnore ? [ ],
      requestTimeout ? null,
      apiKeyEnv ? if servarr then "${lib.toUpper app}__AUTH__APIKEY" else null,
      # Also pins the pod to k3s-prd-0, the node with the iGPU.
      gpu ? false,
      # null: no OIDC, LAN only.
      oidcGroup ? "media",
      args ? [ ],
    }:
    let
      labels."app.kubernetes.io/name" = name;
      namespace = "media";
      hostname = methods.mkAppHostname name;
      serviceHostname = "${name}.${namespace}.svc.cluster.local";
      envPrefix = lib.toUpper app;
      # Host filtering admits localhost, not the pod IP.
      probe = {
        path = probePath;
        port = "http";
        httpHeaders = [
          {
            name = "Host";
            value = "localhost";
          }
        ];
      };
      apiKey = mkMediaApiKey name;
      apiKeySecret = apiKey.item;
      application = {
        inherit namespace;
        flux.dependsOn = [
          "kopiur-config"
        ]
        ++ lib.optional (apiKeyEnv != null) "external-secrets-config";

        imports =
          lib.optional (oidcGroup != null) (
            methods.mkOidcAuth {
              inherit name hostname;
              httpRouteName = name;
              group = oidcGroup;
            }
          )
          ++ lib.mapAttrsToList (volume: v: {
            resources = methods.mkHostPathClaim {
              inherit namespace;
              name = "${name}-${volume}";
              inherit (v) path;
            };
          }) hostPaths;

        resources =
          methods.mkKopiurBackup {
            inherit name uid storage;
            ignore = [
              "/MediaCover"
              "/Definitions"
              "/Backups"
              "/Sentry"
              "/UpdateLogs"
              "/logs"
              "/logs.db*"
            ]
            ++ backupIgnore;
          }
          // lib.optionalAttrs (apiKeyEnv != null) {
            externalSecrets.${apiKeySecret}.spec = methods.mkGeneratedSecret apiKey;
          }
          // {
            ciliumNetworkPolicies.${name} =
              with methods.netpol;
              mkPolicy labels {
                ingress = [
                  (gatewayIngress port)
                  (fromPods { } [ port ])
                ];
                egress = [
                  (worldEgress egressPorts)
                  { toEndpoints = [ { } ]; }
                ];
              };

            deployments.${name}.spec = {
              replicas = 1;
              strategy.type = "Recreate";
              selector.matchLabels = labels;
              template = {
                metadata = { inherit labels; };
                spec = {
                  automountServiceAccountToken = false;
                  securityContext = {
                    runAsNonRoot = true;
                    runAsUser = uid;
                    runAsGroup = uid;
                    fsGroup = uid;
                    fsGroupChangePolicy = "OnRootMismatch";
                    seccompProfile.type = "RuntimeDefault";
                  }
                  // lib.optionalAttrs (supplementalGroups != [ ]) { inherit supplementalGroups; };
                  containers.${name} = {
                    image = "ghcr.io/home-operations/${app}:${tag}";
                    env =
                      lib.mapAttrs (_: value: { inherit value; }) (
                        lib.optionalAttrs servarr {
                          "${envPrefix}__AUTH__METHOD" = "External";
                          "${envPrefix}__AUTH__REQUIRED" = "DisabledForLocalAddresses";
                          "${envPrefix}__SERVER__ALLOWEDHOSTS" = "${hostname},${serviceHostname}";
                          "${envPrefix}__LOG__DBENABLED" = "false";
                          # Overrides the imported config.xml's level.
                          "${envPrefix}__LOG__LEVEL" = "info";
                          "${envPrefix}__LOG__CONSOLEFORMAT" = "Clef";
                        }
                        // env
                      )
                      // lib.optionalAttrs (apiKeyEnv != null) {
                        ${apiKeyEnv}.valueFrom.secretKeyRef = {
                          name = apiKeySecret;
                          key = apiKey.field;
                        };
                      };
                    ports.http.containerPort = port;
                    startupProbe = {
                      httpGet = probe;
                      failureThreshold = 60;
                    };
                    livenessProbe.httpGet = probe;
                    readinessProbe.httpGet = probe;
                    securityContext = {
                      allowPrivilegeEscalation = false;
                      readOnlyRootFilesystem = true;
                      capabilities.drop = [ "ALL" ];
                    };
                    resources = {
                      requests = {
                        cpu = cpuRequest;
                        memory = memoryRequest;
                      };
                      limits = {
                        memory = memoryLimit;
                      }
                      // lib.optionalAttrs gpu { "devic.es/intel-gpu" = 1; };
                    };
                    volumeMounts = {
                      "/config".name = "config";
                      # The log files have no off switch.
                      "/config/logs".name = "logs";
                      "/tmp".name = "tmp";
                    }
                    // lib.mapAttrs' (
                      volume: v:
                      lib.nameValuePair v.mountPath (
                        {
                          name = volume;
                        }
                        // lib.optionalAttrs (v.readOnly or false) { readOnly = true; }
                        // lib.optionalAttrs (v ? mountPropagation) { inherit (v) mountPropagation; }
                      )
                    ) hostPaths;
                  }
                  // lib.optionalAttrs (args != [ ]) { inherit args; };
                  volumes = {
                    config.persistentVolumeClaim.claimName = name;
                    logs.emptyDir = { };
                    tmp.emptyDir = { };
                  }
                  // lib.mapAttrs (volume: _: {
                    persistentVolumeClaim.claimName = "${name}-${volume}";
                  }) hostPaths;
                };
              };
            };

            services.${name}.spec = {
              selector = labels;
              ports.http = {
                inherit port;
                targetPort = "http";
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
                (
                  {
                    backendRefs = [ { inherit name port; } ];
                  }
                  // lib.optionalAttrs (requestTimeout != null) { timeouts.request = requestTimeout; }
                )
              ];
            };
          };
      };
    in
    {
      applications = {
        ${name} = application;
      }
      // lib.optionalAttrs (oidcGroup != null) {
        envoy-gateway.resources.httpRoutes."${name}-public" = methods.mkGatewayTunnelRoute hostname;
      };
    };
in
{
  den.clusterMethods = {
    mkMediaApp = cluster: mkMediaApp cluster.methods;
    mkMediaApiKey = _: mkMediaApiKey;
    mkHostPathClaim = _: mkHostPathClaim;
  };
}
