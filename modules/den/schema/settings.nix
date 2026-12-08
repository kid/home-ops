# Typed per-host aspect settings, read as `host.settings.<aspect>.<name>`.
{ den, lib, ... }:
{
  den.reservedKeys = [ "settings" ];

  den.schema.host.imports = [
    {
      options.settings = lib.mkOption {
        type = import ./_settings-type.nix { inherit den lib; };
        default = { };
        description = "Per-aspect typed settings";
      };
    }
  ];
}
