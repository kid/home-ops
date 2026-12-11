# Provisions authorized SSH keys for a resolved { host, user } scope.
_: {
  den.aspects.system.users.ssh-keys.includes = [
    (
      { host, user }:
      {
        name = "system.users.ssh-keys/${user.userName}@${host.name}";
        nixos.users.users.${user.userName}.openssh.authorizedKeys.keys = user.sshKeys;
      }
    )
  ];
}
