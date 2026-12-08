# refresh-nix-hash and the renovate-operator executor image that carries it.
_: {
  perSystem =
    { pkgs, ... }:
    {
      packages.refresh-nix-hash = pkgs.callPackage ./_refresh-nix-hash.nix { };
      images.renovate = pkgs.callPackage ./_image.nix { };
    };
}
