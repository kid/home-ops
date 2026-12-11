# Named tofu stacks, for resources no cluster or RouterOS device owns.
{ lib, den, ... }:
{
  config.den.schema.tofuStack.isEntity = true;

  options.den.tofuStacks = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }:
        {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "Stack name: its directory under generated/stacks/ and its `just tofu` key";
            };

            tofu.dependsOn = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Stack keys (dir under generated/stacks/, dashed) that `just tofu-all` runs before this one";
            };

            aspect = lib.mkOption {
              type = lib.types.raw;
              default = den.aspects.${name} or { };
              defaultText = "den.aspects.<name>";
              description = "Aspect whose `tofu` content (with its includes') makes up the stack";
            };
          };
        }
      )
    );
    default = { };
    description = "Named tofu stacks, for resources no cluster or RouterOS device owns";
  };
}
