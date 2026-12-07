# Helm chart derivations from the pins under charts/, as `charts.<org>.<chart>`.
{
  inputs,
  config,
  lib,
  withSystem,
  ...
}:
{
  flake-file.inputs = {
    nix-kube-generators.url = "github:farcaller/nix-kube-generators/810dcf792081790648ba9ae705b9a2286115ace8";
    haumea = {
      url = "github:nix-community/haumea/v0.2.2";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Only for its helmupdater CLI; charts come from the local pins.
    nixhelm = {
      url = "github:farcaller/nixhelm";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # Without it, helmupdater's uv2nix venv builds from source.
  flake-file.nixConfig = {
    extra-substituters = [ "https://nixhelm.cachix.org" ];
    extra-trusted-public-keys = [
      "nixhelm.cachix.org-1:esqauAsR4opRF0UsGrA6H3gD21OrzMnBBYvJXeddjtY="
    ];
  };

  flake.chartsMetadata = inputs.haumea.lib.load {
    src = ../../charts;
    transformer = inputs.haumea.lib.transformers.liftDefault;
  };

  flake.chartsDerivations = lib.genAttrs config.systems (
    system:
    withSystem system (
      { pkgs, ... }:
      let
        kubelib = inputs.nix-kube-generators.lib { inherit pkgs; };
      in
      inputs.haumea.lib.load {
        src = ../../charts;
        loader = _: path: kubelib.downloadHelmChart (import path);
        transformer = inputs.haumea.lib.transformers.liftDefault;
      }
    )
  );
}
