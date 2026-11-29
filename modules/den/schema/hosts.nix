# Host extensions for the access-control pattern (den's "Access Control &
# Environments" guide): a host's own login gates, added to the fleet's
# (modules/den/policies/users.nix).
{ lib, ... }:
{
  den.schema.host.imports = [
    {
      # den.accessGroups names; checked in modules/den/policies/users.nix,
      # since den's host merge doesn't apply an enum's element check.
      options.system-access-groups = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Login gates for this host, added to the fleet's";
      };
    }
  ];
}
