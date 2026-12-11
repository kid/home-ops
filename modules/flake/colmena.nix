# Colmena hive over nixosConfigurations, for hosts opting in via fleet.colmena.deployment.
{
  inputs,
  lib,
  config,
  den,
  ...
}:
let
  allHosts = lib.foldl' (acc: system: acc // (config.den.hosts.${system} or { })) { } config.systems;

  derivedTags =
    name:
    let
      host = allHosts.${name};
    in
    lib.optionals (host.hasAspect den.aspects.services.k3s.node-base) [
      "k3s"
      "k3s-${host.settings.services.k3s.clusterName}"
      (if host.hasAspect den.aspects.services.k3s.agent then "k3s-agent" else "k3s-server")
    ];
in
{
  config.flake-file.inputs.colmena = {
    url = "github:nix-community/colmena";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.stable.follows = "nixpkgs";
  };

  options.fleet.colmena.deployment = lib.mkOption {
    type = lib.types.attrsOf (lib.types.attrsOf lib.types.anything);
    default = { };
    description = "Per-host colmena `deployment.*` settings; only hosts listed here are colmena nodes";
  };

  config.flake.colmenaHive = inputs.colmena.lib.makeHive (
    {
      meta = {
        nixpkgs = import inputs.nixpkgs { system = "x86_64-linux"; };
        # Carries versionSuffix/revision, so the toplevel matches nixosConfigurations.
        specialArgs.lib = inputs.nixpkgs.lib;
      };
      # Root has no SSH keys: log in as the invoking user and sudo.
      defaults.deployment.targetUser = lib.mkDefault null;
    }
    // lib.mapAttrs (name: deployment: {
      # Two modules, so derived and hand-written tags concatenate.
      imports = config.flake.nixosConfigurations.${name}._module.args.modules ++ [
        { inherit deployment; }
        { deployment.tags = derivedTags name; }
      ];
    }) config.fleet.colmena.deployment
  );
}
