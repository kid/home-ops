# kube-login <cluster>: adds a kubectl context logging in through Kanidm with kubelogin.
{
  config,
  den,
  lib,
  ...
}:
let
  clusters = lib.filterAttrs (
    _: cluster: cluster.includesAspect den.aspects.kubernetes.default.apiserver
  ) config.den.clusters;

  allHosts = lib.foldl' (acc: system: acc // (config.den.hosts.${system} or { })) { } config.systems;

  nodeAddress =
    name:
    let
      members =
        allHosts
        |> builtins.attrNames
        |> builtins.filter (
          host:
          allHosts.${host}.hasAspect den.aspects.services.k3s.node-base
          && allHosts.${host}.settings.services.k3s.clusterName == name
        );
    in
    config.den.devices.${builtins.head members}.address;

  caseArm =
    name: cluster:
    let
      login = cluster.methods.kubeLogin;
    in
    ''
      ${lib.escapeShellArg name})
        node=${lib.escapeShellArg (nodeAddress name)}
        server=${lib.escapeShellArg "https://${login.server}:6443"}
        issuer=${lib.escapeShellArg login.issuerUrl}
        client_id=${lib.escapeShellArg login.clientId}
        group=${lib.escapeShellArg login.group}
        ;;
    '';

  known = clusters |> builtins.attrNames |> lib.concatStringsSep " ";
in
{
  perSystem =
    { pkgs, ... }:
    {
      packages.kube-login = pkgs.writeShellApplication {
        name = "kube-login";
        runtimeInputs = [
          pkgs.kubectl
          pkgs.openssh
        ];
        text = ''
          cluster=''${1:?usage: kube-login <cluster> (known: ${known})}

          case "$cluster" in
          ${clusters |> lib.mapAttrsToList caseArm |> lib.concatStrings}
          *)
            echo "kube-login: unknown cluster '$cluster' (known: ${known})" >&2
            exit 1
            ;;
          esac

          ca=$(mktemp)
          trap 'rm -f "$ca"' EXIT

          echo "==> Fetching the API server CA from $node..."
          ssh "$node" sudo cat /var/lib/rancher/k3s/server/tls/server-ca.crt >"$ca"

          kubectl config set-cluster "$cluster" \
            --server="$server" \
            --certificate-authority="$ca" \
            --embed-certs=true

          kubectl config set-credentials "$cluster-oidc" \
            --exec-api-version=client.authentication.k8s.io/v1 \
            --exec-interactive-mode=Never \
            --exec-command=kubectl \
            --exec-arg=oidc-login \
            --exec-arg=get-token \
            --exec-arg=--oidc-issuer-url="$issuer" \
            --exec-arg=--oidc-client-id="$client_id" \
            --exec-arg=--oidc-extra-scope=groups_name

          kubectl config set-context "$cluster" --cluster="$cluster" --user="$cluster-oidc"
          kubectl config use-context "$cluster"

          echo "==> Context $cluster ready. 'kubectl auth whoami' opens Kanidm in your browser and should list the group $group."
        '';
      };
    };
}
