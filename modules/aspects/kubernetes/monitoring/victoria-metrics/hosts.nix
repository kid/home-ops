# Where the hosts' journal collectors send OTLP: k3s nodes straight to VLSingle
# (fixed ClusterIP, no cluster DNS), other hosts to an insert-only VMAuth.
{ config, lib, ... }:
let
  otlpPath = "/insert/opentelemetry/.*";
  vmauthPort = 8427;
  wireguardPeers =
    config.den.routerosDevices
    |> lib.attrValues
    |> lib.concatMap (d: lib.attrValues (d.aspect.routerosInputs.wireguard.inputs.peers or { }))
    |> map (p: "${p.address}/32");
in
{
  den.aspects.kubernetes.monitoring.victoria-metrics.hosts.k8s-manifests =
    { cluster, ... }:
    {
      # Untyped: the VMAuth type would re-merge the chart's VMAuth and lose targetRefs entries.
      applications.victoria-metrics.yamls = [
        (builtins.toJSON {
          apiVersion = "operator.victoriametrics.com/v1beta1";
          kind = "VMAuth";
          metadata = {
            name = "hosts";
            namespace = "monitoring";
          };
          spec = {
            logFormat = "json";
            configReloaderExtraArgs.loggerFormat = "json";
            port = toString vmauthPort;
            unauthorizedUserAccessSpec.targetRefs = [
              {
                crd = {
                  kind = "VLSingle";
                  name = "victoria-metrics";
                  namespace = "monitoring";
                };
                paths = [ otlpPath ];
              }
            ];
            # Local keeps the hosts' addresses for the policy below.
            serviceSpec = {
              useAsDefault = true;
              metadata.annotations = cluster.methods.lbIpamAnnotations "logs";
              spec = {
                type = "LoadBalancer";
                externalTrafficPolicy = "Local";
              };
            };
            resources = {
              requests = {
                cpu = "10m";
                memory = "32Mi";
              };
              limits.memory = "64Mi";
            };
          };
        })
      ];

      applications.victoria-metrics.resources = {
        services.vlsingle-hosts.spec = {
          clusterIP = cluster.networks.services.assignments.vlsingle-hosts;
          selector = {
            "app.kubernetes.io/name" = "vlsingle";
            "app.kubernetes.io/instance" = "victoria-metrics";
          };
          ports = [
            {
              name = "http";
              port = 9428;
              targetPort = 9428;
            }
          ];
        };
        ciliumNetworkPolicies = with cluster.methods.netpol; {
          # The other nodes' collectors; the default-deny policy already
          # admits the local host's.
          vlsingle-hosts = mkPolicy { "app.kubernetes.io/name" = "vlsingle"; } {
            ingress = [
              {
                fromEntities = [ "remote-node" ];
                toPorts = tcp [ 9428 ];
              }
            ];
          };
          vmauth-hosts =
            mkPolicy
              {
                "app.kubernetes.io/name" = "vmauth";
                "app.kubernetes.io/instance" = "hosts";
              }
              {
                ingress = [
                  {
                    fromCIDR = [ config.den.fleet.networks.Trusted.cidr ] ++ wireguardPeers;
                    toPorts = tcp [ vmauthPort ];
                  }
                ];
              };
        };
      };
    };
}
