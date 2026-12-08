# Nix-built container images, pushed by CI to ghcr.io/kid/home-ops-<name> tagged by Nix hash.
{ flake-parts-lib, lib, ... }:
{
  options.perSystem = flake-parts-lib.mkPerSystemOption {
    options.images = lib.mkOption {
      type = lib.types.lazyAttrsOf lib.types.package;
      default = { };
      description = "Nix-built container images, pushed by CI and referenced by manifests.";
    };
  };

  config.perSystem =
    { config, ... }:
    {
      legacyPackages = {
        inherit (config) images;
        imageRefs =
          config.images |> lib.mapAttrs (name: image: "ghcr.io/kid/home-ops-${name}:${image.imageTag}");
      };
    };
}
