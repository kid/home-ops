# checks.nixos-<host>: builds every host's toplevel; flake check alone doesn't instantiate them.
{ config, lib, ... }:
{
  perSystem =
    { system, ... }:
    {
      checks =
        config.flake.nixosConfigurations
        |> lib.filterAttrs (_: nixos: nixos.pkgs.stdenv.hostPlatform.system == system)
        |> lib.mapAttrs' (
          name: nixos: lib.nameValuePair "nixos-${name}" nixos.config.system.build.toplevel
        );
    };
}
