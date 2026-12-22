# Home Assistant's plugins image (./_image.nix), pushed by CI.
_: {
  perSystem =
    { pkgs, ... }:
    {
      images.home-assistant-plugins = pkgs.callPackage ./_image.nix { };
    };
}
