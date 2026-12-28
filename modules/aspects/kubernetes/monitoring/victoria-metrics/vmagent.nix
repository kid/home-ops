# VMAgent and the scrapes no app ships itself: the kubelet's, the API
# server's and k3s' embedded control plane.
{ lib, ... }:
{
  den.aspects.kubernetes.monitoring.victoria-metrics.firewall-ports =
    { cluster, ... }:
    [
      {
        port = 10259;
        protocol = "TCP";
        description = "kube-scheduler metrics";
        from = [ "cluster" ];
        controlPlane = true;
      }
      {
        port = 10257;
        protocol = "TCP";
        description = "kube-controller-manager metrics";
        from = [ "cluster" ];
        controlPlane = true;
      }
    ]
    ++ lib.optional (cluster.k3s.datastore == "etcd") {
      port = 2381;
      protocol = "TCP";
      description = "etcd metrics";
      from = [ "cluster" ];
      controlPlane = true;
    };

  den.aspects.kubernetes.monitoring.victoria-metrics.k8s-manifests =
    {
      cluster,
      lib,
      k3s-nodes ? [ ],
      ...
    }:
    let
      k3sNodeAddresses =
        k3s-nodes |> lib.filter (n: n.address != null && n.role == "server") |> map (n: n.address);

      # Every k3s control-plane port serves the whole process registry (~80k series).
      processMetrics = "rest_client|process|go";

      # That registry outgrows vmagent's default 16 MiB scrape limit.
      maxScrapeSize = "64MiB";

      mkStaticScrapeEndpoint =
        {
          job,
          port,
          keep,
        }:
        {
          targets = map (address: "${address}:${toString port}") k3sNodeAddresses;
          labels.job = job;
          bearerTokenFile = "/var/run/secrets/kubernetes.io/serviceaccount/token";
          scheme = "https";
          tlsConfig.insecureSkipVerify = true;
          max_scrape_size = maxScrapeSize;
          metricRelabelConfigs = [
            {
              action = "keep";
              sourceLabels = [ "__name__" ];
              regex = "(${keep}|${processMetrics})_.*";
            }
          ];
        };

      # The scrapes' names, kept from the k8s-stack chart's release.
      release = "victoria-metrics";
      vmsingleUrl = "http://vmsingle-victoria-metrics.monitoring.svc.cluster.local.:8428";

      # The kubelet's endpoints, one VMNodeScrape each: their job label is the
      # upstream rules' and dashboards' `kubelet`.
      mkKubeletScrape = extra: {
        spec = {
          scheme = "https";
          interval = "30s";
          scrapeTimeout = "5s";
          honorLabels = true;
          honorTimestamps = false;
          bearerTokenFile = "/var/run/secrets/kubernetes.io/serviceaccount/token";
          tlsConfig = {
            caFile = "/var/run/secrets/kubernetes.io/serviceaccount/ca.crt";
            insecureSkipVerify = true;
          };
          selector = { };
          relabelConfigs = [
            {
              action = "labelmap";
              regex = "__meta_kubernetes_node_label_(.+)";
            }
            {
              sourceLabels = [ "__metrics_path__" ];
              targetLabel = "metrics_path";
            }
            {
              targetLabel = "job";
              replacement = "kubelet";
            }
          ];
          metricRelabelConfigs = [
            {
              action = "labeldrop";
              regex = "(uid)";
            }
            {
              action = "labeldrop";
              regex = "(id|name)";
            }
            {
              action = "drop";
              source_labels = [ "__name__" ];
              regex = "(rest_client_request_duration_seconds_bucket|rest_client_request_duration_seconds_sum|rest_client_request_duration_seconds_count)";
            }
          ]
          ++ extra.metricRelabelConfigs or [ ];
        }
        // removeAttrs extra [ "metricRelabelConfigs" ];
      };
    in
    {
      applications.victoria-metrics = {
        resources.ciliumNetworkPolicies.vmagent =
          with cluster.methods.netpol;
          mkPolicy { "app.kubernetes.io/name" = "vmagent"; } { egress = [ clusterEgress ]; };

        # No CPU limit: the operator's default throttled vmagent.
        resources.vmAgents.victoria-metrics.spec = {
          logFormat = "json";
          # The CR's logFormat doesn't reach the config reloader.
          configReloaderExtraArgs.loggerFormat = "json";
          extraArgs."promscrape.streamParse" = "true";
          scrapeInterval = "20s";
          selectAllByDefault = true;
          remoteWrite = [ { url = "${vmsingleUrl}/api/v1/write"; } ];
          resources = {
            requests = {
              cpu = "100m";
              memory = "384Mi";
            };
            limits.memory = "512Mi";
          };
        };

        resources.vmNodeScrapes = {
          "${release}-kubelet" = mkKubeletScrape {
            max_scrape_size = maxScrapeSize;
            metricRelabelConfigs = [
              {
                action = "drop";
                source_labels = [ "__name__" ];
                regex = "(apiserver|etcd|scheduler|apiextensions|workqueue)_.*";
              }
            ];
          };
          "${release}-cadvisor" = mkKubeletScrape { path = "/metrics/cadvisor"; };
          "${release}-probes" = mkKubeletScrape { path = "/metrics/probes"; };
        };

        resources.vmServiceScrapes."${release}-kube-api-server".spec = {
          jobLabel = "component";
          namespaceSelector.matchNames = [ "default" ];
          selector.matchLabels = {
            component = "apiserver";
            provider = "kubernetes";
          };
          endpoints = [
            {
              port = "https";
              scheme = "https";
              max_scrape_size = maxScrapeSize;
              bearerTokenFile = "/var/run/secrets/kubernetes.io/serviceaccount/token";
              tlsConfig = {
                caFile = "/var/run/secrets/kubernetes.io/serviceaccount/ca.crt";
                serverName = "kubernetes";
              };
            }
          ];
        };

        resources.vmStaticScrapes.k3s-control-plane.spec.targetEndpoints = [
          (mkStaticScrapeEndpoint {
            job = "kube-scheduler";
            port = 10259;
            keep = "scheduler";
          })
          (mkStaticScrapeEndpoint {
            job = "kube-controller-manager";
            port = 10257;
            keep = "workqueue|node_collector|garbagecollector|pv_collector|[a-z_]+_controller|root_ca_cert_publisher";
          })
        ]
        # --etcd-expose-metrics serves plain HTTP on 2381; 2379 wants a client cert.
        ++ lib.optional (cluster.k3s.datastore == "etcd") {
          targets = map (address: "${address}:2381") k3sNodeAddresses;
          labels.job = "kube-etcd";
        };
      };
    };
}
