# Cluster -> nixidy collection policy.
{
  lib,
  den,
  config,
  inputs,
  self,
  withSystem,
  ...
}:
{
  flake-file.inputs.nixidy = {
    url = "github:arnarg/nixidy/f54e74f1e1426f8a28f2377cbe5bb4ba743156cf";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # nixidy expects the den-wrapped `{ imports = [...]; }` module list verbatim.
  den.policies.cluster-to-nixidy =
    { cluster, ... }:
    config.systems
    |> lib.unique
    |> map (
      system:
      den.lib.policy.instantiate {
        name = "${cluster.name}-nixidy";
        class = "k8s-manifests";
        intoAttr = [
          "nixidyEnvs"
          system
          cluster.name
        ];
        instantiate =
          { modules, ... }:
          withSystem system (
            { pkgs, ... }:
            inputs.nixidy.lib.mkEnv {
              inherit pkgs modules;
              charts = self.chartsDerivations.${system};
              # Always x86_64-linux: an image's tag is its Nix hash, so a darwin render would name another tag.
              extraSpecialArgs.images = withSystem "x86_64-linux" (
                { config, ... }: config.legacyPackages.imageRefs
              );
            }
          );
      }
    );

  den.schema.cluster.includes = [
    den.policies.cluster-to-nixidy
  ];
}
