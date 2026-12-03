# Where the hosts' collectors (modules/aspects/system/logs.nix) send their
# journals, as OTLP to VLSingle:
# - k3s nodes: VLSingle itself, at the fixed vlsingle-hosts ClusterIP (hosts
#   don't resolve cluster DNS);
# - other hosts: an insert-only VMAuth at the `logs` LoadBalancer address,
#   open to Trusted and the WireGuard peers, so the LAN can't read or delete.
{ config, lib, ... }:
let
  otlpPath = "/insert/opentelemetry/.*";
  vmauthPort = 8427;
  # The WireGuard peers (fw13 away from home), by address.
  wireguardPeers =
    config.den.routerosDevices
    |> lib.attrValues
    |> lib.concatMap (d: lib.attrValues (d.aspect.routerosInputs.wireguard.inputs.peers or { }))
    |> map (p: "${p.address}/32");
in
{
  den.aspects.kubernetes.victoria-metrics-hosts.k8s-manifests =
    { cluster, ... }:
    {
      # Untyped: importing the VMAuth type would re-merge the chart's own
      # VMAuth, and its targetRefs list loses entries.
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
