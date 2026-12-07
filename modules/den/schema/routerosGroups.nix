# Custom RouterOS group policies, keyed by the `routeros`-labelled access group.
{ lib, ... }:
{
  options.den.routerosGroups = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }:
        {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "Group name";
            };
            description = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = "Human-readable description of the group";
            };
            policies = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "RouterOS group policies";
            };
          };
        }
      )
    );
    default = { };
    description = "Custom RouterOS group definitions";
  };
}
