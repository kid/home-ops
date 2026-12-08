# NixOS VM integration tests, under legacyPackages so `nix flake check` skips them.
{ inputs, ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      args = {
        inherit pkgs inputs;
        modulesTree = inputs.import-tree ../.;
      };
    in
    {
      legacyPackages.integration-tests =
        import ../../tests/integration/k3s.nix args // import ../../tests/integration/impermanence.nix args;
    };
}
