# Generates .sops.yaml from Nix instead of hand-maintaining it: human
# recipients sourced from den.users.registry, plus one path-scoped rule per
# host that has a committed age key (modules/flake/provision-host-key.nix)
# and one per cluster whose member hosts have committed keys. `.sops.yaml`
# becomes generated output, like generated/**.
#
# Every recipient is a post-quantum age1pq1... key: a file is only as strong
# as its weakest recipient, and the ciphertext is public.
#
# pkgs.formats.yaml renders the attrset straight to YAML — no hand-built
# templating needed, unlike _render-lib.nix's HCL renderer.
{
  config,
  den,
  lib,
  self,
  ...
}:
let
  # Every registry user's ageRecipients, not just kid's — a service account
  # has none, so this naturally stays human-only without singling out a user
  # by name.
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

  # A host without a committed key yet (not provisioned via
  # provision-host-key) just doesn't get a rule — no error.
  provisionedHosts = builtins.filter (host: builtins.pathExists (hostAgePubKeyPath host)) hostNames;

  # sops-nix decrypts with the host's age key (sops.age.keyFile,
  # modules/aspects/system/impermanence/impermanence.nix).
  hostRule = host: {
    path_regex = "secrets/hosts/${host}/.*";
    key_groups = [
      {
        age = humanKeys ++ [ (hostAgePubKey host) ];
      }
    ];
  };

  # den.clusters is a flat registry (not per-system, unlike den.hosts —
  # clusters aren't tied to one architecture).
  clusterNames = builtins.attrNames (config.den.clusters or { });

  allHosts = lib.foldl' (acc: system: acc // (config.den.hosts.${system} or { })) { } config.systems;

  # A cluster's k3s nodes (settings.k3s.clusterName == cluster) that have
  # their own committed key, in provisioned-host key order — sops-nix
  # (modules/aspects/services/k3s/external-secrets.nix) decrypts
  # cluster-scoped secrets (e.g. the 1Password service account token) on
  # each such host with that host's own age key, so this file needs each
  # member host's key as a recipient.
  clusterMemberHostKeys =
    cluster:
    provisionedHosts
    |> builtins.filter (
      host:
      allHosts.${host}.hasAspect den.aspects.k3s.node-base
      && allHosts.${host}.settings.k3s.clusterName == cluster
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
  # `nix run .#write-flake` writes .sops.yaml, ahead of every other generated
  # file (index 101: user hooks start above 100), so a hook that encrypts with
  # its recipients sees the current ones.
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
