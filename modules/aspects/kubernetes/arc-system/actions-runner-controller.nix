# GitHub Actions runners, one scale set per repository (`runs-on: <repo>`), building
# on the node's Nix daemon. Never for forks: fixed-output derivations bypass netpols.
_:
let
  controllerNamespace = "arc-system";
  controllerName = "arc";
  runnerNamespace = "arc-runners";
  # renovate: datasource=docker depName=ghcr.io/actions/actions-runner
  runnerTag = "2.339.1@sha256:c42d2486c3e48af611257202bf1616cceaa916d5b56d5a1c84a5a138d206e84f";
  # The GitHub App must be installed on each of them.
  repositories = [
    "home-ops"
    "neovim"
  ];
  githubSecret = "arc-github-app";
  # 1Password item holding the GitHub App; the private key is base64.
  githubItem = "github-arc-app";
  metricsPort = 8080;
  # Kills a listener whose worker hasn't started this long after acknowledging
  # a job, which otherwise hangs for good (actions/runner#4703).
  workerStartTimeout = 120;

  publicHttpsEgress = {
    toCIDRSet = [
      {
        cidr = "0.0.0.0/0";
        except = [
          "10.0.0.0/8"
          "172.16.0.0/12"
          "192.168.0.0/16"
          "100.64.0.0/10"
        ];
      }
    ];
    toPorts = [
      {
        ports = [
          {
            port = "443";
            protocol = "TCP";
          }
        ];
      }
    ];
  };
in
{
  den.aspects.kubernetes.arc-system.actions-runner-controller.k8s-manifests =
    {
      charts,
      cluster,
      config,
      lib,
      pkgs,
      ...
    }:
    let
      dashboardSrc = pkgs.fetchFromGitHub {
        owner = "actions";
        repo = "actions-runner-controller";
        # renovate: datasource=github-releases depName=actions/actions-runner-controller versioning=regex:^gha-runner-scale-set-(?<major>\d+)\.(?<minor>\d+)\.(?<patch>\d+)$
        rev = "gha-runner-scale-set-0.15.1";
        hash = "sha256-kkwWr/LpD9ggMGye+aeBgHUWWM9aV2os3fYAVgG/J2Y=";
      };
      # The scrape honors the metrics' own namespace label, the scale set's, so
      # the controller's namespace is read from its controller-runtime metrics.
      systemNamespaceQuery = "label_values(gha_controller_running_listeners,namespace)";
      dashboard =
        let
          json = builtins.readFile "${dashboardSrc}/docs/gha-runner-scale-set-controller/samples/grafana-dashboard/ARC-Autoscaling-Runner-Set-Monitoring.json";
        in
        assert lib.assertMsg (lib.hasInfix systemNamespaceQuery json)
          "ARC dashboard: the SystemNamespace variable's query changed";
        builtins.replaceStrings
          [ systemNamespaceQuery ]
          [
            ''label_values(controller_runtime_active_workers{controller=\"autoscalingrunnerset\"},namespace)''
          ]
          json;
    in
    {
      podSecurity.namespaces.${runnerNamespace} = "privileged";

      applications.actions-runner-controller = {
        namespace = controllerNamespace;
        flux.dependsOn = [
          "victoria-metrics"
          "grafana-operator"
        ];

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          actions-runner-controller = mkPolicy { } {
            ingress = [ (scrapeIngress [ metricsPort ]) ];
            egress = [
              apiserverEgress
              publicHttpsEgress
            ];
          };
        };

        # The watchdog above frees a hung runner's slot; this catches whatever
        # else keeps a scale set's jobs from starting.
        resources.vmRules.actions-runner-controller.spec.groups = [
          {
            name = "actions-runner-controller";
            rules = [
              {
                alert = "ArcJobsNotStarting";
                expr = "gha_assigned_jobs > 0 and gha_running_jobs == 0";
                for = "15m";
                labels.severity = "warning";
                annotations.summary = "Scale set {{ $labels.name }} has had jobs assigned and none running for 15 minutes";
              }
            ];
          }
        ];

        resources.vmPodScrapes.actions-runner-controller.spec = {
          selector.matchExpressions = [
            {
              key = "app.kubernetes.io/component";
              operator = "In";
              values = [
                "controller-manager"
                "runner-scale-set-listener"
              ];
            }
          ];
          podTargetLabels = [
            "actions.github.com/scale-set-name"
            "actions.github.com/scale-set-namespace"
          ];
          podMetricsEndpoints = [
            {
              port = "metrics";
              honorLabels = true;
            }
          ];
        };

        resources.grafanaDashboards.actions-runner-controller.spec = {
          instanceSelector.matchLabels.dashboards = "grafana";
          allowCrossNamespaceImport = true;
          json = dashboard;
          datasources = [
            {
              inputName = "DS_PROMETHEUS";
              datasourceName = "Prometheus";
            }
          ];
        };

        helm.releases.actions-runner-controller = {
          chart = charts.actions.gha-runner-scale-set-controller;
          values = {
            fullnameOverride = controllerName;
            flags = {
              logLevel = "info";
              logFormat = "json";
            };
            metrics = {
              controllerManagerAddr = ":${toString metricsPort}";
              listenerAddr = ":${toString metricsPort}";
              listenerEndpoint = "/metrics";
            };
            podSecurityContext = {
              # The image's user, 65532.
              runAsNonRoot = true;
              seccompProfile.type = "RuntimeDefault";
            };
            securityContext = {
              allowPrivilegeEscalation = false;
              readOnlyRootFilesystem = true;
              capabilities.drop = [ "ALL" ];
            };
            resources = {
              requests = {
                cpu = "10m";
                memory = "64Mi";
              };
              limits.memory = "256Mi";
            };
          };
        };
      };

      applications.actions-runners = {
        namespace = runnerNamespace;
        flux.dependsOn = [
          "external-secrets-config"
          "actions-runner-controller"
        ];

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          actions-runners = mkPolicy { } {
            egress = [ publicHttpsEgress ];
          };
        };

        resources.externalSecrets.${githubSecret}.spec = {
          secretStoreRef = {
            name = "onepassword";
            kind = "ClusterSecretStore";
          };
          target.name = githubSecret;
          data = [
            {
              # ARC takes the App's client ID here too.
              secretKey = "github_app_id";
              remoteRef.key = "${githubItem}/credentials/client-id";
            }
            {
              secretKey = "github_app_installation_id";
              remoteRef.key = "${githubItem}/credentials/installation-id";
            }
            {
              secretKey = "github_app_private_key";
              remoteRef = {
                key = "${githubItem}/credentials/private-key";
                decodingStrategy = "Base64";
              };
            }
          ];
        };

        helm.releases = lib.genAttrs repositories (repo: {
          chart = charts.actions.gha-runner-scale-set;
          values = {
            githubConfigUrl = "https://github.com/${
              cluster.nixidy.repository |> builtins.match "https://github\\.com/([^/]+)/.*" |> builtins.head
            }/${repo}";
            githubConfigSecret = githubSecret;
            runnerScaleSetName = repo;
            minRunners = 0;
            # Every job builds on the same node's daemon: one at a time per
            # repository.
            maxRunners = 1;
            # The chart would look the controller up in the live cluster.
            controllerServiceAccount = {
              namespace = controllerNamespace;
              name = controllerName;
            };
            # A template replaces the termination grace period: keep the controller's 60s.
            listenerTemplate.spec = {
              securityContext = {
                runAsNonRoot = true;
                seccompProfile.type = "RuntimeDefault";
              };
              terminationGracePeriodSeconds = 60;
              containers = [
                {
                  name = "listener";
                  securityContext = {
                    allowPrivilegeEscalation = false;
                    readOnlyRootFilesystem = true;
                    capabilities.drop = [ "ALL" ];
                  };
                }
              ];
            };
            template.spec = {
              containers = [
                {
                  name = "runner";
                  image = "ghcr.io/actions/actions-runner:${runnerTag}";
                  command = [
                    "/bin/bash"
                    "-c"
                    ''
                      (
                        until grep -qs 'Acknowledging runner request' /home/runner/_diag/Runner_*.log; do sleep 5; done
                        sleep ${toString workerStartTimeout}
                        if ! compgen -G '/home/runner/_diag/Worker_*.log' >/dev/null; then
                          echo "No Runner.Worker ${toString workerStartTimeout}s after acknowledging a job request (actions/runner#4703): killing the listener"
                          pkill -KILL -x Runner.Listener
                        fi
                      ) &
                      exec /home/runner/run.sh
                    ''
                  ];
                  env = [
                    {
                      name = "PATH";
                      value = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/nix/var/nix/profiles/system/sw/bin";
                    }
                    {
                      name = "NIX_REMOTE";
                      value = "daemon";
                    }
                    {
                      # The image has no nix.conf; the daemon's settings stay the host's.
                      name = "NIX_CONFIG";
                      value = "experimental-features = nix-command flakes pipe-operators";
                    }
                  ];
                  resources = {
                    requests = {
                      cpu = "500m";
                      memory = "1Gi";
                    };
                    # Evaluation only: the builds run in the daemon's cgroup.
                    limits.memory = "8Gi";
                  };
                  volumeMounts = [
                    {
                      name = "nix-store";
                      mountPath = "/nix/store";
                      readOnly = true;
                    }
                    {
                      name = "nix-daemon-socket";
                      mountPath = "/nix/var/nix/daemon-socket";
                    }
                    {
                      name = "nix-profiles";
                      mountPath = "/nix/var/nix/profiles";
                      readOnly = true;
                    }
                  ];
                }
              ];
              volumes = [
                {
                  name = "nix-store";
                  hostPath = {
                    path = "/nix/store";
                    type = "Directory";
                  };
                }
                {
                  name = "nix-daemon-socket";
                  hostPath = {
                    path = "/nix/var/nix/daemon-socket";
                    type = "Directory";
                  };
                }
                {
                  name = "nix-profiles";
                  hostPath = {
                    path = "/nix/var/nix/profiles";
                    type = "Directory";
                  };
                }
              ];
            };
          };

          # The controller deletes a runner set whose app.kubernetes.io/version
          # isn't its own, so that label survives the default transformer.
          transformer =
            manifests:
            let
              version =
                (lib.findFirst (m: m.kind == "AutoscalingRunnerSet") null manifests)
                .metadata.labels."app.kubernetes.io/version";
            in
            config.nixidy.defaults.helm.transformer manifests
            |> map (
              m:
              if m.kind == "AutoscalingRunnerSet" then
                lib.recursiveUpdate m { metadata.labels."app.kubernetes.io/version" = version; }
              else
                m
            );
        });
      };
    };
}
