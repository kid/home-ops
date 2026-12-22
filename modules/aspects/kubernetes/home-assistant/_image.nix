# The plugins image (./_plugins.nix), mounted by Home Assistant as an image volume.
{
  callPackage,
  dockerTools,
  fetchFromGitHub,
  lib,
}:
dockerTools.streamLayeredImage {
  name = "home-ops/home-assistant-plugins";
  # Copies, not store symlinks: a subPath mount can't follow a link out of the volume.
  extraCommands =
    import ./_plugins.nix { inherit callPackage fetchFromGitHub; }
    |> lib.mapAttrsToList (
      path: src: ''
        mkdir -p ${dirOf path}
        cp -r ${src} ${path}
      ''
    )
    |> lib.concatStrings;
}
