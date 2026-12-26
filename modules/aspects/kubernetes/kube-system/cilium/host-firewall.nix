# builtins.toJSON (valid YAML) avoids hand-indented YAML silently nesting `ingress`/`toPorts` wrong.
{ lib, ... }:
{
  den.aspects.kubernetes.kube-system.cilium.host-firewall.k8s-manifests =
    {
      cluster,
      firewall-ports ? [ ],
      k3s-nodes ? [ ],
      ...
    }:
    let
      hostPorts = [
        {
          port = 22;
          protocol = "TCP";
          description = "SSH";
          from = [ "world" ];
        }
        {
          port = 6443;
          protocol = "TCP";
          description = "kube-apiserver";
          # world: LAN clients via the kube-api LoadBalancer IP.
          from = [
            "cluster"
            "world"
          ];
          controlPlane = true;
        }
        {
          port = 10250;
          protocol = "TCP";
          description = "kubelet";
          from = [ "cluster" ];
        }
      ];

      ports = firewall-ports ++ hostPorts;
      isControlPlane = p: p.controlPlane or false;

      # Cilium rejects a rule combining fromEntities and fromCIDR.
      mkRules =
        field: key: ports:
        ports
        |> lib.filter (p: p.${key} or [ ] != [ ])
        |> lib.groupBy (p: p.${key} |> lib.sort lib.lessThan |> lib.concatStringsSep ",")
        |> lib.mapAttrsToList (
          _: group: {
            ${field} = (builtins.head group).${key};
            toPorts = [
              {
                ports = map (
                  p:
                  {
                    port = toString p.port;
                    inherit (p) protocol;
                  }
                  // lib.optionalAttrs (p ? endPort) { inherit (p) endPort; }
                ) group;
              }
            ];
          }
        );
      mkIngress = ports: mkRules "fromEntities" "from" ports ++ mkRules "fromCIDR" "fromCIDR" ports;

      # Host endpoint labels: Cilium drops kubernetes.io/* but keeps node-role.kubernetes.io/*.
      mkPolicy = name: nodeSelector: ingress: {
        apiVersion = "cilium.io/v2";
        kind = "CiliumClusterwideNetworkPolicy";
        metadata.name = name;
        spec = { inherit nodeSelector ingress; };
      };

      servers =
        k3s-nodes
        |> lib.filter (n: n.address != null && n.role == "server")
        |> map (n: n.address)
        |> lib.sort lib.lessThan;
      etcdPorts = [
        {
          ports = [
            {
              port = "2379";
              endPort = 2380;
              protocol = "TCP";
            }
          ];
        }
      ];
      # etcd: a joining server is world until its Cilium runs, and CIDR rules don't
      # match remote-node. On every node: an agent turning server loses the API first.
      etcdIngress = lib.optionals (cluster.k3s.datastore == "etcd" && servers != [ ]) [
        {
          fromEntities = [ "remote-node" ];
          toPorts = etcdPorts;
        }
        {
          fromCIDR = map (a: "${a}/32") servers;
          toPorts = etcdPorts;
        }
      ];

      icmpIngress = [
        {
          fromEntities = [
            "cluster"
            "world"
          ];
          icmps = [
            {
              fields = [
                {
                  family = "IPv4";
                  type = "EchoRequest";
                }
                {
                  family = "IPv6";
                  type = "EchoRequest";
                }
              ];
            }
          ];
        }
      ];

      policies = [
        (mkPolicy "node-host-firewall" { } (
          mkIngress (lib.filter (p: !isControlPlane p) ports) ++ etcdIngress ++ icmpIngress
        ))
        (mkPolicy "node-host-firewall-control-plane" {
          matchLabels."node-role.kubernetes.io/control-plane" = "true";
        } (mkIngress (lib.filter isControlPlane ports)))
      ];
    in
    {
      applications.cilium.yamls =
        policies |> lib.filter (p: p.spec.ingress != [ ]) |> map builtins.toJSON;
    };
}
