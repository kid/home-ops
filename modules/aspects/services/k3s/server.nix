# k3s server aspect, plus the node's `k3s-nodes` quirk entry.
# A rebuilt initServer creates a new cluster instead of rejoining: rebuild it with the others.
{
  config,
  den,
  lib,
  ...
}:
let
  clusters = config.den.clusters or { };

  allHosts = lib.foldl' (acc: system: acc // (config.den.hosts.${system} or { })) { } config.systems;

  # A cluster's servers: hosts that set k3s.clusterName and have a device address.
  serversOf =
    clusterName:
    allHosts
    |> builtins.attrNames
    |> lib.sort lib.lessThan
    |> lib.filter (
      name:
      let
        host = allHosts.${name};
      in
      host.hasAspect den.aspects.services.k3s.node-base
      && !(host.hasAspect den.aspects.services.k3s.agent)
      && host.settings.services.k3s.clusterName == clusterName
      && config.den.devices ? ${name}
    );
in
{
  den.aspects.services.k3s.server = {
    includes = [
      den.aspects.services.k3s.containerd
      den.aspects.services.k3s.node-base
    ];

    k3s-nodes =
      { host, ... }:
      {
        hostname = host.name;
        address = (config.den.devices.${host.name} or { }).address or null;
        role = "server";
        cluster = host.settings.services.k3s.clusterName;
      };

    persist.directories = [
      "/etc/rancher"
      "/var/lib/kubelet"
      "/var/lib/rancher"
    ];

    nixos =
      {
        host,
        lib,
        ...
      }:
      let
        inherit (host.settings.services.k3s) clusterName;
        cluster = clusters.${clusterName};
        podCIDR = cluster.networks.pods.cidr;
        serviceCIDR = cluster.networks.services.cidr;
        nodeIp = (config.den.devices.${host.name} or { }).address or null;
        login =
          if cluster.includesAspect den.aspects.kubernetes.apiserver then cluster.methods.kubeLogin else null;
        etcd = cluster.k3s.datastore == "etcd";
        appsGatewayIp = cluster.networks.loadBalancer.assignments.apps-gateway or null;

        servers = serversOf clusterName;
        peers = lib.optionals (lib.elem host.name servers) (lib.remove host.name servers);
        initServer = if lib.elem cluster.k3s.initServer peers then cluster.k3s.initServer else null;
        shouldInit = etcd && (peers == [ ] || cluster.k3s.initServer == host.name);
        joinServer = if initServer != null then initServer else lib.head peers;
      in
      {
        assertions = [
          {
            assertion = cluster.k3s.initServer == null || lib.elem cluster.k3s.initServer servers;
            message = "den.clusters.${clusterName}.k3s.initServer (${toString cluster.k3s.initServer}) is not one of the cluster's servers: ${lib.concatStringsSep ", " servers}";
          }
          {
            assertion = etcd || (lib.length servers <= 1 && cluster.k3s.initServer == null);
            message = "den.clusters.${clusterName}.k3s.datastore is sqlite, which allows one server and no initServer; servers: ${lib.concatStringsSep ", " servers}";
          }
        ];

        # The API server fetches its OIDC issuer's discovery document from Kanidm at startup: a
        # rebuilt cluster's DNS record for it can be missing or stale until external-dns runs.
        networking.hosts =
          lib.mkIf (cluster.includesAspect den.aspects.kubernetes.kanidm && appsGatewayIp != null)
            {
              ${appsGatewayIp} = [ cluster.methods.kanidm.domain ];
            };

        services.k3s = {
          enable = true;
          role = "server";
          clusterInit = shouldInit;
          serverAddr =
            lib.mkIf (etcd && !shouldInit)
              "https://${config.den.devices.${joinServer}.address}:6443";
          extraFlags = [
            "--disable=coredns"
            "--disable=local-storage"
            "--disable=metrics-server"
            # Flux owns the Gateway API CRDs; k3s's chart would take them over.
            "--disable=gateway-api-crd"
            "--cluster-cidr=${podCIDR}"
            "--service-cidr=${serviceCIDR}"
            # Bare path: cadvisor's --containerd dials it verbatim and silently fails with a scheme.
            "--container-runtime-endpoint=/run/containerd/containerd.sock"
          ]
          ++ lib.optional etcd "--etcd-expose-metrics"
          ++ [
            "--kube-scheduler-arg=bind-address=0.0.0.0"
            "--kube-controller-manager-arg=bind-address=0.0.0.0"
          ]
          ++ lib.optional (nodeIp != null) "--node-ip=${nodeIp}"
          # A single server needs no leader election: its lease renewals dominate etcd's writes.
          ++ lib.optionals (servers == [ host.name ]) [
            "--kube-controller-manager-arg=leader-elect=false"
            "--kube-scheduler-arg=leader-elect=false"
            "--kube-cloud-controller-manager-arg=leader-elect=false"
          ]
          ++ lib.optionals (login != null) [
            "--tls-san=${login.server}"
            "--kube-apiserver-arg=oidc-issuer-url=${login.issuerUrl}"
            "--kube-apiserver-arg=oidc-client-id=${login.clientId}"
            "--kube-apiserver-arg=oidc-groups-claim=groups"
            # Without these the username is "<issuer>#<sub>", an opaque UUID. The prefix keeps OIDC
            # names apart from built-in ones (system:*); RBAC binds the group, not the user.
            "--kube-apiserver-arg=oidc-username-claim=preferred_username"
            "--kube-apiserver-arg=oidc-username-prefix=oidc:"
            # Kanidm signs ID tokens with ES256; kube-apiserver only accepts RS256 by default.
            "--kube-apiserver-arg=oidc-signing-algs=ES256"
          ];
        };
      };
  };
}
