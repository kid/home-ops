# Kanidm via the kaniop operator: `oauth-grant` groups and admitted users become its groups and persons.
{ acl, config, ... }:
{
  den.clusterMethods.kanidm =
    cluster:
    let
      domain = cluster.methods.mkAppHostname "idm";
      origin = "https://${domain}";
    in
    {
      inherit domain origin;
      ref = {
        name = "idm";
        namespace = "kanidm";
      };
      issuer = clientId: "${origin}/oauth2/openid/${clientId}";
    };

  den.aspects.kubernetes.kanidm.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      lib,
      ...
    }:
    let
      inherit (cluster.methods.kanidm) ref domain origin;
      inherit (ref) namespace;
      appId = 389;
      # Tracks kaniop's kanidm_client; the custom datasource has no digest.
      # renovate: datasource=custom.kaniop-kanidm depName=docker.io/kanidm/server
      serverTag = "1.12.4";
      tlsSecretName = "${ref.name}-tls";
      serviceHostname = "${ref.name}.${namespace}.svc.cluster.local";
      # kaniop names the StatefulSet <Kanidm>-<replica group>.
      replicaGroup = "default";
      dataClaim = "kanidm-data-${ref.name}-${replicaGroup}-0";
      backupName = "kanidm";
      clusterCa = {
        name = "cluster-ca";
        kind = "ClusterIssuer";
        group = "cert-manager.io";
      };
      kanidmLabels = {
        "app.kubernetes.io/name" = "kanidm";
        "kanidm.kaniop.rs/cluster" = ref.name;
      };
      operatorLabels = component: {
        "app.kubernetes.io/name" = "kaniop";
        "app.kubernetes.io/component" = component;
      };
      persons =
        config.den.users.registry
        |> lib.filterAttrs (_: acl.admits (acl.gatesFor cluster))
        |> lib.mapAttrs (_: u: u // { allGroups = acl.closure u.groups; });
    in
    {
      applications.envoy-gateway.resources.httpRoutes.kanidm-public =
        cluster.methods.mkGatewayTunnelRoute domain;

      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "kaniop";
          chart = charts.pando85.kaniop;
          kindFilter = [
            "Kanidm"
            "KanidmGroup"
            "KanidmPersonAccount"
            "KanidmOAuth2Client"
          ];
        })
      ];

      applications.kaniop = {
        inherit namespace;
        flux.dependsOn = [ "cert-manager" ];

        helm.releases.kaniop = {
          chart = charts.pando85.kaniop;
          values = {
            # A Helm pre-install hook; the crds/ are rendered anyway.
            crdApply.enabled = false;
            logging.format = "json";

            metrics = {
              enabled = true;
              serviceMonitor.enabled = true;
            };

            resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "256Mi";
            };

            webhook = {
              enabled = true;
              logging.format = "json";
              certManager = {
                enabled = true;
                # The chart's schema takes no group.
                issuerRef = { inherit (clusterCa) name kind; };
              };
              resources = {
                requests = {
                  cpu = "10m";
                  memory = "32Mi";
                };
                limits.memory = "64Mi";
              };
            };
          };
        };

        resources = {
          # The chart points CA injection at a root CA it doesn't create with issuerRef set.
          validatingWebhookConfigurations.kaniop-webhook.metadata.annotations."cert-manager.io/inject-ca-from" =
            lib.mkForce "${namespace}/kaniop-webhook-cert";

          ciliumNetworkPolicies = with cluster.methods.netpol; {
            kaniop-operator = mkPolicy (operatorLabels "operator") {
              ingress = [ (scrapeIngress [ 8080 ]) ];
              egress = [
                apiserverEgress
                (toPods kanidmLabels [ 8443 ])
              ];
            };
            kaniop-webhook = mkPolicy (operatorLabels "webhook") {
              ingress = [ (webhookIngress 8443) ];
              egress = [ apiserverEgress ];
            };
          };
        };
      };

      # Separate from the operator: its webhook must serve first.
      applications.kanidm = {
        inherit namespace;
        flux.dependsOn = [
          "kaniop"
          "kopiur-config"
          "cert-manager"
        ];

        resources =
          cluster.methods.mkKopiurBackup {
            name = backupName;
            uid = appId;
            existingClaim = dataClaim;
          }
          // {
            ciliumNetworkPolicies.kanidm =
              with cluster.methods.netpol;
              mkPolicy kanidmLabels {
                ingress = [
                  (gatewayIngress 8443)
                  (fromPods (operatorLabels "operator") [ 8443 ])
                ];
              };

            kanidms.${ref.name} = {
              spec = {
                inherit domain origin tlsSecretName;
                image = "docker.io/kanidm/server:${serverTag}";
                replicaGroups = [
                  {
                    name = replicaGroup;
                    replicas = 1;
                    resources = {
                      requests = {
                        cpu = "50m";
                        memory = "128Mi";
                      };
                      limits.memory = "512Mi";
                    };
                  }
                ];

                personNamespaceSelector = { };
                groupNamespaceSelector = { };
                oauth2ClientNamespaceSelector = { };
                serviceAccountNamespaceSelector = { };

                env = [
                  # Only Envoy and the operator reach the pod.
                  {
                    name = "KANIDM_TRUST_X_FORWARDED_FOR";
                    value = "true";
                  }
                  # Consistent dumps for kopiur's volume snapshots.
                  {
                    name = "KANIDM_ONLINE_BACKUP_PATH";
                    value = "/data/backups";
                  }
                  {
                    name = "KANIDM_ONLINE_BACKUP_SCHEDULE";
                    value = "00 03 * * *";
                  }
                  {
                    name = "KANIDM_ONLINE_BACKUP_VERSIONS";
                    value = "7";
                  }
                ];

                storage.volumeClaimTemplate.spec = {
                  storageClassName = cluster.storage.replicatedClass;
                  accessModes = [ "ReadWriteOncePod" ];
                  resources.requests.storage = "1Gi";
                  dataSourceRef = {
                    apiGroup = "kopiur.home-operations.com";
                    kind = "Restore";
                    name = backupName;
                  };
                };

                securityContext = {
                  runAsNonRoot = true;
                  runAsUser = appId;
                  runAsGroup = appId;
                  fsGroup = appId;
                  fsGroupChangePolicy = "OnRootMismatch";
                  seccompProfile.type = "RuntimeDefault";
                };
                containers = [
                  {
                    name = "kanidm";
                    securityContext = {
                      allowPrivilegeEscalation = false;
                      capabilities.drop = [ "ALL" ];
                    };
                  }
                ];
                automountServiceAccountToken = false;
              };
            };

            kanidmPersonAccounts = lib.mapAttrs (_: u: {
              spec = {
                kanidmRef.name = ref.name;
                personAttributes = {
                  displayname = u.displayName;
                }
                // lib.optionalAttrs (u.mail != [ ]) { inherit (u) mail; };
              };
            }) persons;

            kanidmGroups =
              lib.genAttrs (config.den.accessGroups |> builtins.attrNames |> acl.labelled "oauth-grant") (group: {
                spec = {
                  kanidmRef.name = ref.name;
                  members = persons |> lib.filterAttrs (_: u: lib.elem group u.allGroups) |> builtins.attrNames;
                }
                // lib.optionalAttrs (acl.labelled "mfa" [ group ] != [ ]) {
                  accountPolicy.credentialTypeMinimum = "mfa";
                };
              })
              // {
                # Kanidm takes the smallest auth-expiry across groups; it also ends OAuth2 logins.
                idm-all-accounts.spec = {
                  kanidmRef.name = ref.name;
                  kanidmName = "idm_all_accounts";
                  accountPolicy = {
                    authSessionExpiry = 30 * 24 * 3600;
                    # Must be set: kaniop purges unset fields and Kanidm restores them, hot-looping.
                    privilegeExpiry = 600;
                  };
                };
              };

            certificates.${tlsSecretName}.spec = {
              secretName = tlsSecretName;
              dnsNames = [
                domain
                ref.name
                serviceHostname
              ];
              privateKey = {
                algorithm = "ECDSA";
                size = 256;
                encoding = "PKCS8";
              };
              issuerRef = clusterCa;
            };

            backendTLSPolicies.${ref.name} = {
              spec = {
                targetRefs = [
                  {
                    kind = "Service";
                    inherit (ref) name;
                    group = "";
                  }
                ];
                validation = {
                  hostname = serviceHostname;
                  caCertificateRefs = [
                    {
                      kind = "ConfigMap";
                      name = "cluster-ca";
                      group = "";
                    }
                  ];
                };
              };
            };

            httpRoutes.${ref.name} = {
              spec = {
                parentRefs = [
                  {
                    group = "gateway.networking.k8s.io";
                    kind = "Gateway";
                    name = "apps";
                    namespace = "envoy-gateway-system";
                    sectionName = "https";
                  }
                ];
                hostnames = [ domain ];
                rules = [
                  {
                    matches = [
                      {
                        path = {
                          type = "PathPrefix";
                          value = "/";
                        };
                      }
                    ];
                    backendRefs = [
                      {
                        group = "";
                        kind = "Service";
                        inherit (ref) name;
                        port = 8443;
                        weight = 1;
                      }
                    ];
                  }
                ];
              };
            };
          };
      };
    };
}
