# Lets host-included aspects add groups to the privileged user without naming it.
_: {
  den.aspects.system.users.privileged.includes = [
    (
      { host, user }:
      {
        name = "system.users.privileged/${user.userName}@${host.name}";
        nixos =
          { config, lib, ... }:
          {
            options.users.privilegedGroups = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "Groups the host's privileged user joins";
            };
            config.users.users.${user.userName}.extraGroups = config.users.privilegedGroups;
          };
      }
    )
  ];
}
