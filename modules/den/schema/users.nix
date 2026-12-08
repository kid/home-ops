# User entity schema and registry; host access is derived from login gates.
{ lib, den, ... }:
let
  # Built from the user kind so den.schema.user.imports apply to entries.
  registryUserType = den.lib.schema.mkInstanceType {
    strict = den.schema.user.isStrict;
    extraModules = [
      (
        { name, config, ... }:
        {
          config._module.args.user = config;
          options = {
            userName = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "User account name";
            };

            aspect = lib.mkOption {
              type = lib.types.raw;
              default = den.aspects.${name} or { };
              defaultText = "den.aspects.<name>";
              description = "Aspect that configures this user";
            };

            groups = lib.mkOption {
              type = lib.types.listOf (lib.types.enum (builtins.attrNames den.accessGroups));
              default = [ ];
              description = "den.accessGroups this user is directly in";
            };

            sshKeys = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "SSH public keys for this user";
            };

            # SSH keys can't be post-quantum, so they aren't sops recipients.
            ageRecipients = lib.mkOption {
              type = lib.types.listOf (lib.types.strMatching "age1pq1[a-z0-9]+");
              default = [ ];
              description = "Post-quantum age recipients (age1pq1...) that can decrypt this repo's sops files";
            };

            hashedPassword = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = "!";
              description = "NixOS users.users.<name>.hashedPassword placeholder (real hashes/1Password wiring are a separate task)";
            };

            displayName = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "Full name (Kanidm displayname)";
            };

            mail = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Email addresses, primary first (Kanidm mail)";
            };
          };
        }
      )
    ];
  } den.schema.user;
in
{
  config.den.schema.user.isEntity = true;
  # Read unconditionally by den's built-in batteries, so it needs a default.
  config.den.schema.user.classes = lib.mkDefault [ ];

  options.den.users.registry = lib.mkOption {
    type = lib.types.attrsOf registryUserType;
    default = { };
    description = "User registry with extended schema for fleet policy resolution";
  };
}
