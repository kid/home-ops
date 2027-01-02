# The Rex server image, built on the rex flake input that modules/aspects/home/rex declares.
_: {
  perSystem =
    { inputs', pkgs, ... }:
    {
      images.rex = pkgs.callPackage ./_image.nix { inherit (inputs'.rex.packages) rex; };
    };
}
