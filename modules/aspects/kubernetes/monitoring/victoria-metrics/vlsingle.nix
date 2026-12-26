# VLSingle, the logs store, at logs.<domain>.
{ den, lib, ... }:
{
  den.aspects.kubernetes.monitoring.victoria-metrics.k8s-manifests =
    { cluster, ... }:
    let
      backup = import ./_backup.nix {
        inherit den lib cluster;
        claim = "vlsingle-victoria-metrics";
      };
    in
    {
      applications.victoria-metrics = {
        imports = [
          backup.module
          (import ./_route.nix {
            inherit cluster;
            name = "vlsingle";
            host = "logs";
            port = 9428;
          })
        ];

        resources.ciliumNetworkPolicies.vlsingle =
          with cluster.methods.netpol;
          mkPolicy { "app.kubernetes.io/name" = "vlsingle"; } {
            ingress = [
              (gatewayIngress 9428)
              (fromPods { "app.kubernetes.io/name" = "mcp-victorialogs"; } [ 9428 ])
            ];
          };

        resources.vlSingles.victoria-metrics.spec = {
          logFormat = "json";
          retentionPeriod = "30d";
          extraArgs."vmalert.proxyURL" = "http://vmalert-victoria-metrics.monitoring.svc.cluster.local.:8080";
          storage = {
            storageClassName = cluster.storage.replicatedClass;
            accessModes = [ "ReadWriteOncePod" ];
            resources.requests.storage = "5Gi";
          }
          // backup.restoredFrom;
          resources = {
            requests = {
              cpu = "10m";
              memory = "512Mi";
            };
            limits.memory = "1Gi";
          };
        };
      };
    };
}
