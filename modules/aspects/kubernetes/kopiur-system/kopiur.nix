{ den, lib, ... }:
let
  # Root, to read every file whatever its owner and restore original owners.
  rootMover = {
    securityContext = {
      runAsUser = 0;
      runAsGroup = 0;
      runAsNonRoot = false;
    };
    privilegedMode = true;
  };

  # uid must match the app's pod: the mover only reads files it owns or world-readable ones.
  mkKopiurBackup =
    cluster:
    {
      name,
      uid ? 1000,
      storage ? "1Gi",
      existingClaim ? null,
      ignore ? [ ],
      r2 ? true,
    }:
    let
      claim = if existingClaim == null then name else existingClaim;
      full = "${name}-full";
      fromLocal = cluster.kopiur.restoreFrom == "local";
      staging.storageClassName = cluster.storage.localClass;
      moverResources.requests = {
        cpu = "50m";
        memory = "192Mi";
      };
      clusterRepository = repository: {
        kind = "ClusterRepository";
        name = repository;
      };
      restored = r2 || fromLocal;
    in
    lib.optionalAttrs (existingClaim == null) {
      persistentVolumeClaims.${name}.spec = {
        storageClassName = cluster.storage.replicatedClass;
        accessModes = [ "ReadWriteOncePod" ];
        resources.requests.storage = storage;
      }
      // lib.optionalAttrs restored {
        dataSourceRef = {
          apiGroup = "kopiur.home-operations.com";
          kind = "Restore";
          inherit name;
        };
      };
    }
    // {
      snapshotPolicies =
        lib.optionalAttrs r2 {
          ${name}.spec = {
            repository = clusterRepository "r2";
            credentialProjection.enabled = true;
            inherit staging;
            mover = {
              securityContext = {
                runAsUser = uid;
                runAsGroup = uid;
              };
              resources = moverResources;
            };
            sources = [ { pvc.name = claim; } ];
            identity = {
              username = name;
              hostname = name;
            };
            retention = {
              keepDaily = 14;
              keepWeekly = 4;
            };
          }
          // lib.optionalAttrs (ignore != [ ]) {
            # Replaces kopiur's default rules wholesale.
            files.ignoreRules = [ "/lost+found" ] ++ ignore;
          };
        }
        // lib.optionalAttrs cluster.kopiur.local {
          ${full}.spec = {
            repository = clusterRepository "local";
            credentialProjection.enabled = true;
            inherit staging;
            # A full run walks every file: Plex's peaked at 608Mi.
            mover = rootMover // {
              resources = {
                requests = moverResources.requests // {
                  memory = "512Mi";
                };
                limits.memory = "1Gi";
              };
            };
            sources = [ { pvc.name = claim; } ];
            identity = {
              username = full;
              hostname = full;
            };
            retention = {
              keepDaily = 7;
              keepWeekly = 4;
            };
            files.ignoreRules = [ "/lost+found" ];
          };
        };
      snapshotSchedules =
        lib.optionalAttrs (r2 && cluster.kopiur.backups) {
          ${name}.spec = {
            policyRef.name = name;
            schedule = {
              cron = "H * * * *";
              jitter = "5m";
              runOnCreate = false;
            };
          };
        }
        // lib.optionalAttrs (cluster.kopiur.local && cluster.kopiur.backups) {
          ${full}.spec = {
            policyRef.name = full;
            schedule = {
              cron = "H 1 * * *";
              jitter = "30m";
              runOnCreate = false;
            };
          };
        };
      restores = lib.optionalAttrs restored {
        ${name}.spec = {
          target.populator = { };
          # A restore-only rebuild from local must not start from an empty volume.
          policy.onMissingSnapshot = if fromLocal && !cluster.kopiur.backups then "Fail" else "Continue";
          credentialProjection.enabled = true;
        }
        // (
          if fromLocal then
            {
              repository = clusterRepository "local";
              # An identity without its sourcePath matches no snapshot.
              source.identity = {
                username = full;
                hostname = full;
                sourcePath = "/pvc/${claim}";
              };
              mover = rootMover;
            }
          else
            {
              source.fromPolicy = {
                inherit name;
                offset = 0;
              };
            }
        );
      };
    };
in
{
  den.clusterMethods.mkKopiurBackup = mkKopiurBackup;

  den.aspects.kubernetes.kopiur-system.kopiur.app-datasets =
    { cluster, ... }:
    lib.optionals cluster.kopiur.local [
      (
        cluster.methods.appDataset "kopiur-local"
        // {
          # kopia already compresses and encrypts its blobs.
          properties = {
            recordsize = "1M";
            compression = "off";
          };
          sanoid = {
            autosnap = true;
            autoprune = true;
            hourly = 0;
            daily = 14;
            monthly = 0;
            yearly = 0;
          };
          nfs = true;
          writer = cluster.name;
        }
      )
    ];

  den.aspects.kubernetes.kopiur-system.kopiur.k8s-manifests =
    {
      charts,
      generators,
      cluster,
      config,
      ...
    }:
    let
      r2Endpoint = "${cluster.cloudflare.accountId}.r2.cloudflarestorage.com";
      inherit (cluster.kopiur) local;
      # Without kopiur.backups (a restore-only rebuild) it opens ReadOnly.
      writesLocal = local && cluster.kopiur.backups;
      restoresLocal =
        cluster.kopiur.restoreFrom == "local"
        && (
          local
          || throw "kopiur: cluster ${cluster.name} restores from local without kopiur.local: only a cluster's own nodes can reach its local repository"
        );
      # Exported with root_squash and kopia writes 0600, so everything runs as nobody.
      localBackend.filesystem = {
        path = "/repo";
        volume.nfs = {
          server = cluster.methods.nfsServer;
          inherit (cluster.methods.appDataset "kopiur-local") path;
        };
      };
      nobody = {
        runAsUser = 65534;
        runAsGroup = 65534;
      };
      appsName = config.nixidy.appOfApps.name;
      # kopiur refuses root movers until their namespace opts in.
      privilegedNamespaces =
        config.applications
        |> lib.filterAttrs (n: _: n != appsName)
        |> lib.filterAttrs (
          _: app:
          lib.any (o: o.spec.mover.privilegedMode or null == true) (
            lib.attrValues app.resources.snapshotPolicies ++ lib.attrValues app.resources.restores
          )
        )
        |> lib.mapAttrsToList (_: app: app.namespace)
        |> lib.unique;
    in
    {
      nixidy.applicationImports = [
        (generators.fromChartCRDModule {
          name = "kopiur";
          chart = charts.home-operations.kopiur;
          kindFilter = [
            "ClusterRepository"
            "SnapshotSchedule"
            "Restore"
            "SnapshotPolicy"
          ];
        })
      ];

      applications.${appsName}.resources.namespaces = lib.genAttrs privilegedNamespaces (_: {
        metadata.annotations."kopiur.home-operations.com/privileged-movers" = "true";
      });

      # Root movers and the NFS volume are past restricted.
      podSecurity.namespaces =
        lib.genAttrs privilegedNamespaces (_: "baseline")
        // lib.optionalAttrs local { kopiur-system = "baseline"; };

      applications.kopiur = {
        namespace = "kopiur-system";

        resources.ciliumNetworkPolicies =
          with cluster.methods.netpol;
          let
            app = component: {
              "app.kubernetes.io/name" = "kopiur";
              "app.kubernetes.io/component" = component;
            };
            r2Egress = fqdnEgress [ r2Endpoint ] [ 443 ];
          in
          {
            kopiur-controller = mkPolicy (app "controller") {
              ingress = [ (scrapeIngress [ 8081 ]) ];
              egress = [
                apiserverEgress
                r2Egress
              ];
            };
            kopiur-webhook = mkPolicy (app "webhook") {
              ingress = [
                (webhookIngress 8443)
                (scrapeIngress [ 8443 ])
              ];
              egress = [ apiserverEgress ];
            };
          };

        resources.ciliumClusterwideNetworkPolicies.kopiur-mover =
          with cluster.methods.netpol;
          mkPolicy { "app.kubernetes.io/managed-by" = "kopiur"; } {
            egress = [
              apiserverEgress
              (fqdnEgress [ r2Endpoint ] [ 443 ])
            ];
          };

        helm.releases.kopiur = {
          chart = charts.home-operations.kopiur;
          values = {
            features.credentialProjection.enabled = true;
            # Lease renewals were most of etcd's writes; Recreate keeps one replica.
            leaderElection.enabled = false;
            logging.format = "json";

            monitoring = {
              serviceMonitor.enabled = true;
              dashboards = {
                enabled = cluster.includesAspect den.aspects.kubernetes.monitoring.grafana-operator;
                grafanaOperator = {
                  enabled = true;
                  matchLabels.dashboards = "grafana";
                };
              };
            };

            resources = {
              requests = {
                cpu = "10m";
                memory = "128Mi";
              };
              limits.memory = "256Mi";
            };

            webhook = {
              serviceMonitor.enabled = true;
              resources = {
                requests = {
                  cpu = "10m";
                  memory = "64Mi";
                };
                limits.memory = "128Mi";
              };
            };
          };
        };

        resources.deployments.kopiur-controller.spec.strategy.type = "Recreate";
      };

      applications.kopiur-config = {
        namespace = "kopiur-system";
        flux.dependsOn = [
          "kopiur"
          "external-secrets-config"
        ];

        resources.externalSecrets.kopiur-r2 = {
          spec = {
            secretStoreRef = {
              name = "onepassword";
              kind = "ClusterSecretStore";
            };
            target.name = "kopiur-r2";
            # This provider ignores `property` for `data[]`: <item>/[section/]<field> only.
            data = [
              {
                secretKey = "AWS_ACCESS_KEY_ID";
                remoteRef.key = "kopiur-r2-credentials/credentials/access-key-id";
              }
              {
                secretKey = "AWS_SECRET_ACCESS_KEY";
                remoteRef.key = "kopiur-r2-credentials/credentials/secret-access-key";
              }
              {
                secretKey = "KOPIA_PASSWORD";
                remoteRef.key = "kopiur-r2-credentials/credentials/repository-password";
              }
            ];
          };
        };

        resources.clusterRepositories.r2.spec = {
          allowedNamespaces.all = true;
          backend.s3 = {
            bucket = "home-ops-${cluster.name}-kopiur";
            endpoint = r2Endpoint;
            region = "auto";
            auth.secretRef = {
              name = "kopiur-r2";
              namespace = "kopiur-system";
            };
          };
          encryption.passwordSecretRef = {
            name = "kopiur-r2";
            key = "KOPIA_PASSWORD";
            namespace = "kopiur-system";
          };
          credentialProjection.allowed = true;
          create.enabled = cluster.kopiur.backups;
        }
        // (
          if cluster.kopiur.backups then
            {
              # Kopia leaves two epochs uncompacted and only advances one during maintenance:
              # hourly backups trip IndexBlobHealth unless runs are frequent and minDuration
              # is well below their interval.
              parameters.epoch.minDuration = "2h";
              maintenance.schedule = {
                # Clear of the full run.
                quick = {
                  cron = "0 2-23/3 * * *";
                  jitter = "30m";
                };
                full = {
                  cron = "0 3 * * *";
                  jitter = "1h";
                };
              };
            }
          else
            { mode = "ReadOnly"; }
        );

        # Same password as r2.
        resources.clusterRepositories.local = lib.mkIf (local || restoresLocal) {
          spec = {
            allowedNamespaces.all = true;
            backend = localBackend;
            encryption.passwordSecretRef = {
              name = "kopiur-r2";
              key = "KOPIA_PASSWORD";
              namespace = "kopiur-system";
            };
            credentialProjection.allowed = true;
            create.enabled = writesLocal;
            # Bootstrap and maintenance; -full policies run as root.
            moverDefaults.securityContext = nobody;
          }
          // (
            if writesLocal then
              {
                parameters.epoch.minDuration = "6h";
                concurrency.maxConcurrentJobs = 1;
              }
            else
              { mode = "ReadOnly"; }
          );
        };
      };
    };
}
