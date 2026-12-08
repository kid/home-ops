# Cilium BGP Control Plane: the LoadBalancer IP pool and peering with the
# bgp.peers routers, whose side is this aspect's `tofu` content.
{ config, lib, ... }:
let
  providerName = "routeros-ebogdum";

  # RouterOS echoes durations back canonically ("1m30s", not "90s"); anything else is drift.
  formatRouterosDuration =
    totalSeconds:
    let
      w = totalSeconds / 604800;
      afterW = totalSeconds - (w * 604800);
      d = afterW / 86400;
      afterD = afterW - (d * 86400);
      h = afterD / 3600;
      afterH = afterD - (h * 3600);
      m = afterH / 60;
      s = afterH - (m * 60);
      segmentsWithoutSeconds =
        lib.optional (w > 0) "${toString w}w"
        ++ lib.optional (d > 0) "${toString d}d"
        ++ lib.optional (h > 0) "${toString h}h"
        ++ lib.optional (m > 0) "${toString m}m";
    in
    lib.concatStrings (
      segmentsWithoutSeconds ++ lib.optional (s > 0 || segmentsWithoutSeconds == [ ]) "${toString s}s"
    );
in
{
  # Pins a LoadBalancer to its assigned address; without one it gets the next free one.
  den.clusterMethods.lbIpamAnnotations =
    cluster: name:
    let
      assignments = cluster.networks.loadBalancer.assignments or { };
    in
    lib.optionalAttrs (assignments ? ${name}) {
      "lbipam.cilium.io/ips" = assignments.${name};
    };

  # Untyped through ebogdum/routeros: RouterOS rejects terraform-routeros's BGP creates.
  den.aspects.kubernetes.cilium-bgp.tofu =
    {
      cluster,
      k3s-nodes,
      ...
    }:
    let
      nodes = k3s-nodes |> lib.filter (n: n.address != null);

      idFor = peer: "cilium_bgp_${peer.name}";
      providerFor = peer: "${providerName}.${peer.name}";

      resourcesFor =
        peer:
        let
          id = idFor peer;
          provider = providerFor peer;
        in
        {
          routeros_routing_bgp_instance.${id} = {
            inherit provider;
            name = "${cluster.name}-bgp";
            as = peer.asn;
            router_id = peer.ip;
            vrf = "main";
          };
          routeros_routing_bgp_template.${id} = {
            inherit provider;
            name = "${cluster.name}-peers";
            as = peer.asn;
            routing_table = "main";
            hold_time = formatRouterosDuration cluster.bgp.holdTimeSeconds;
            keepalive_time = formatRouterosDuration cluster.bgp.keepAliveTimeSeconds;
          };
          routeros_routing_bgp_connection.${id} = {
            inherit provider;
            for_each = nodes |> map (n: lib.nameValuePair n.hostname n.address) |> lib.listToAttrs;
            name = "${cluster.name}-\${each.key}";
            as = peer.asn;
            instance = "\${routeros_routing_bgp_instance.${id}.name}";
            templates = "\${routeros_routing_bgp_template.${id}.name}";
            connect = "true";
            listen = "true";
            afi = "ip";
            routing_table = "main";
            local_role = "ebgp";
            remote_address = "\${each.value}";
            remote_as = cluster.bgp.localAsn;
          };
        };

      loginFor = peer: config.den.aspects.${peer.name}.routerosInputs.base.inputs;
    in
    lib.optionalAttrs (cluster.bgp.peers != [ ]) {
      terraform.required_providers.${providerName} = {
        source = "registry.terraform.io/ebogdum/routeros";
        version = (import ../../../den/batteries/tofu/_providers.nix).routeros-ebogdum.version;
      };

      data.onepassword_item =
        cluster.bgp.peers
        |> map (
          peer:
          lib.nameValuePair (idFor peer) {
            vault = (loginFor peer).op_vault;
            title = (loginFor peer).op_item_routeros;
          }
        )
        |> lib.listToAttrs;

      untyped.provider.${providerName} =
        cluster.bgp.peers
        |> map (
          peer:
          lib.nameValuePair peer.name {
            host = "https://${config.den.routerosDevices.${peer.name}.routerosEndpoint}";
            username = "\${data.onepassword_item.${idFor peer}.username}";
            password = "\${data.onepassword_item.${idFor peer}.password}";
            insecure = true;
          }
        )
        |> lib.listToAttrs;
      untyped.resource = cluster.bgp.peers |> map resourcesFor |> lib.foldl' lib.recursiveUpdate { };

      moved =
        cluster.bgp.peers
        |> lib.concatMap (
          peer:
          map (node: {
            from = "routeros_routing_bgp_connection.${idFor peer}_${node.hostname}";
            to = "routeros_routing_bgp_connection.${idFor peer}[\"${node.hostname}\"]";
          }) nodes
        );
    };

  # Clusters sharing a network emit the same rule; routeros/firewall.nix keeps one.
  den.aspects.kubernetes.cilium-bgp.firewall = { cluster, ... }: [
    {
      inherit (cluster) network;
      input = [
        {
          action = "accept";
          dst_address = (builtins.head cluster.bgp.peers).ip;
          dst_port = 179;
          protocol = "tcp";
          comment = "Allow BGP from k3s nodes to rb5009 for Cilium";
        }
      ];
    }
  ];

  den.aspects.kubernetes.cilium-bgp.k8s-manifests =
    { cluster, ... }:
    let
      inherit (cluster.bgp)
        localAsn
        peers
        holdTimeSeconds
        keepAliveTimeSeconds
        ;
      lbCidr = cluster.networks.loadBalancer.cidr;

      peersJson =
        peers
        |> map (p: {
          inherit (p) name;
          peerASN = p.asn;
          peerAddress = p.ip;
          peerConfigRef.name = "l3-bgp-peer-config";
        })
        |> builtins.toJSON;
    in
    {
      applications.cilium.yamls = [
        ''
          apiVersion: cilium.io/v2
          kind: CiliumLoadBalancerIPPool
          metadata:
            name: pool
          spec:
            allowFirstLastIPs: "No"
            blocks:
              - cidr: "${lbCidr}"
        ''
        ''
          apiVersion: cilium.io/v2
          kind: CiliumBGPAdvertisement
          metadata:
            name: l3-bgp-advertisement
            labels:
              advertise: bgp
          spec:
            advertisements:
              - advertisementType: PodCIDR
              - advertisementType: Service
                service:
                  addresses:
                    - LoadBalancerIP
                selector:
                  matchExpressions:
                    - key: fakeSelector
                      operator: NotIn
                      values:
                        - will-match-and-announce-all-services
        ''
        ''
          apiVersion: cilium.io/v2
          kind: CiliumBGPPeerConfig
          metadata:
            name: l3-bgp-peer-config
          spec:
            timers:
              holdTimeSeconds: ${toString holdTimeSeconds}
              keepAliveTimeSeconds: ${toString keepAliveTimeSeconds}
            families:
              - afi: ipv4
                safi: unicast
                advertisements:
                  matchLabels:
                    advertise: bgp
        ''
        ''
          apiVersion: cilium.io/v2
          kind: CiliumBGPClusterConfig
          metadata:
            name: l3-bgp-cluster-config
          spec:
            nodeSelector:
              matchLabels:
                kubernetes.io/os: linux
            bgpInstances:
              - name: cilium
                localASN: ${toString localAsn}
                peers: ${peersJson}
        ''
      ];
    };
}
