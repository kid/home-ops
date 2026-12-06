# The exportarr sidecars' image (./_image.nix), pushed by CI.
_: {
  perSystem =
    { pkgs, ... }:
    {
      images.exportarr = pkgs.callPackage ./_image.nix { };
    };
}
