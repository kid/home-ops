# VMSingle, the metrics store, at metrics.<domain>.
{ den, lib, ... }:
{
  den.aspects.kubernetes.monitoring.victoria-metrics.k8s-manifests =
    { cluster, ... }:
    let
      backup = import ../_operator-backup.nix {
        inherit den lib cluster;
        claim = "vmsingle-victoria-metrics";
      };
    in
    {
      applications.victoria-metrics = {
        imports = [
          backup.module
          (import ../_operator-route.nix {
            inherit cluster;
            name = "vmsingle";
            host = "metrics";
            port = 8428;
          })
        ];

        resources.ciliumNetworkPolicies.vmsingle =
          with cluster.methods.netpol;
          mkPolicy { "app.kubernetes.io/name" = "vmsingle"; } {
            ingress = [
              (gatewayIngress 8428)
              (fromPods { "app.kubernetes.io/name" = "mcp-victoriametrics"; } [ 8428 ])
            ];
          };

        resources.vmSingles.victoria-metrics.spec = {
          logFormat = "json";
          retentionPeriod = "30d";
          extraArgs."vmalert.proxyURL" = "http://vmalert-victoria-metrics.monitoring.svc.cluster.local.:8080";
          # 15 days of data filled 5Gi and put the storage in read-only mode.
          storage = {
            storageClassName = cluster.storage.replicatedClass;
            accessModes = [ "ReadWriteOncePod" ];
            resources.requests.storage = "10Gi";
          }
          // backup.restoredFrom;
          resources = {
            requests = {
              cpu = "200m";
              memory = "1536Mi";
            };
            limits.memory = "2Gi";
          };
        };
      };
    };
}
