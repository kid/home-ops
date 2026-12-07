# Provisions authorized SSH keys for a resolved { host, user } scope.
_: {
  den.aspects.users.ssh-keys.includes = [
    (
      { host, user }:
      {
        name = "users.ssh-keys/${user.userName}@${host.name}";
        nixos.users.users.${user.userName}.openssh.authorizedKeys.keys = user.sshKeys;
      }
    )
  ];
}
