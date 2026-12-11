# Generates .sops.yaml from the user registry and the hosts' and clusters' committed age keys.
# Every recipient is post-quantum: a file is only as strong as its weakest recipient.
{
  config,
  den,
  lib,
  self,
  ...
}:
let
  humanKeys =
    config.den.users.registry
    |> lib.attrValues
    |> lib.concatMap (u: u.ageRecipients)
    |> lib.unique;

  secretsDir = ../../secrets;
  hostAgePubKeyPath = host: secretsDir + "/hosts/${host}/age-key.pub";
  hostAgePubKey = host: builtins.readFile (hostAgePubKeyPath host) |> lib.removeSuffix "\n";

  hostNames =
    config.systems
    |> lib.concatMap (system: builtins.attrNames (config.den.hosts.${system} or { }))
    |> lib.unique;

  provisionedHosts = builtins.filter (host: builtins.pathExists (hostAgePubKeyPath host)) hostNames;

  hostRule = host: {
    path_regex = "secrets/hosts/${host}/.*";
    key_groups = [
      {
        age = humanKeys ++ [ (hostAgePubKey host) ];
      }
    ];
  };

  clusterNames = builtins.attrNames (config.den.clusters or { });

  allHosts = lib.foldl' (acc: system: acc // (config.den.hosts.${system} or { })) { } config.systems;

  clusterMemberHostKeys =
    cluster:
    provisionedHosts
    |> builtins.filter (
      host:
      allHosts.${host}.hasAspect den.aspects.services.k3s.node-base
      && allHosts.${host}.settings.services.k3s.clusterName == cluster
    )
    |> map hostAgePubKey;

  clusterRule = cluster: {
    path_regex = "secrets/clusters/${cluster}/.*";
    key_groups = [
      {
        age = humanKeys ++ clusterMemberHostKeys cluster;
      }
    ];
  };

  ruledClusters = builtins.filter (cluster: clusterMemberHostKeys cluster != [ ]) clusterNames;

  sopsConfig = {
    creation_rules =
      map hostRule provisionedHosts
      ++ map clusterRule ruledClusters
      ++ [
        {
          key_groups = [ { age = humanKeys; } ];
        }
      ];
    stores.yaml.indent = 2;
  };

  renderedSopsYaml = pkgs: (pkgs.formats.yaml { }).generate "sops-config.yaml" sopsConfig;
in
{
  # Before every other write hook (user hooks start above 100), so they encrypt to current recipients.
  flake-file.write-hooks = [
    {
      index = 101;
      program =
        pkgs:
        pkgs.writeShellApplication {
          name = "write-sops-config";
          text = ''
            install -m 644 "${renderedSopsYaml pkgs}" .sops.yaml
            echo "==> Wrote .sops.yaml"
          '';
        };
    }
  ];

  perSystem =
    { pkgs, ... }:
    {
      checks.sops-config =
        pkgs.runCommandLocal "sops-config-check" { nativeBuildInputs = [ pkgs.diffutils ]; }
          ''
            if ! diff -q "${self}/.sops.yaml" "${renderedSopsYaml pkgs}"; then
              echo ".sops.yaml is stale — run: nix run .#write-flake" >&2
              exit 1
            fi
            touch $out
          '';
    };
}
