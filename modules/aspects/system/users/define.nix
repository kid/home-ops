# Creates the base NixOS account for a resolved { host, user } scope.
{ acl, lib, ... }:
{
  den.aspects.users.define.includes = [
    (
      { host, user }:
      let
        posixGroups = user.groups |> acl.closure |> acl.labelled "posix";
      in
      {
        name = "users.define/${user.userName}@${host.name}";
        nixos = {
          users.users.${user.userName} = {
            isNormalUser = true;
            inherit (user) hashedPassword;
            extraGroups = posixGroups;
          };
          users.groups = lib.genAttrs posixGroups (_: { });
        };
      }
    )
  ];
}
