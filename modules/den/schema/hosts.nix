# Per-host login gates, added to the fleet's.
{ lib, ... }:
{
  den.schema.host.imports = [
    {
      # Checked in modules/den/policies/users.nix: den's host merge skips the enum check.
      options.system-access-groups = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Login gates for this host, added to the fleet's";
      };
    }
  ];
}
