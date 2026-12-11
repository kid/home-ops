# RouterOS device entity schema; each device gets its own tofu stack.
{ lib, den, ... }:
{
  config.den.schema.routerosDevice.isEntity = true;
  # Per-stack inputs read by the routeros aspects; not a content class.
  config.den.reservedKeys = [ "routerosInputs" ];

  options.den.routerosDevices = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }:
        {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "RouterOS device name";
            };

            system-access-groups = lib.mkOption {
              type = lib.types.listOf (lib.types.enum (builtins.attrNames den.accessGroups));
              default = [ ];
              description = "Login gates for this device, added to the fleet's (modules/aspects/routeros/base.nix)";
            };

            hostname = lib.mkOption {
              type = lib.types.str;
              default = name;
              description = "RouterOS hostname (system identity)";
            };

            routerosEndpoint = lib.mkOption {
              type = lib.types.str;
              description = "Address (host[:port] or URL) the routeros provider connects to";
            };

            certificateAltNames = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Subject alt names for this device's TLS certificate";
            };

            tofu.dependsOn = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Stack keys (dir under generated/stacks/, dashed) that `just tofu-all` runs before this device's";
            };

            aspect = lib.mkOption {
              type = lib.types.raw;
              default = den.aspects.${name} or { };
              defaultText = "den.aspects.<name>";
              description = "Aspect that configures this device";
            };
          };
        }
      )
    );
    default = { };
    description = "RouterOS device entity registry for den";
  };
}
