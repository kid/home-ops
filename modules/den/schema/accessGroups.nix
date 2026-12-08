# Access-control group graph: a group's `members` are other groups whose
# members inherit it; `labels` say which consumers read it.
{ lib, config, ... }:
let
  groupNames = lib.mkOption {
    type = lib.types.listOf (lib.types.enum (builtins.attrNames config.den.accessGroups));
    default = [ ];
  };
in
{
  options.den.accessGroups = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          description = lib.mkOption {
            type = lib.types.str;
            default = "";
          };
          labels = lib.mkOption {
            type = lib.types.listOf (
              lib.types.enum [
                "posix"
                "oauth-grant"
                "mfa"
                "routeros"
              ]
            );
            default = [ ];
            description = "Consumers of this group";
          };
          members = groupNames // {
            description = "Groups whose members are also members of this one";
          };
        };
      }
    );
    default = { };
    description = "Access-control group graph";
  };
}
