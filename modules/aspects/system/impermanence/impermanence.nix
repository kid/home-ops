# Impermanent root: only what aspects declare through the `persist` and
# `cache` quirks survives a boot, bind-mounted from /persist or /cache.
{
  den,
  inputs,
  lib,
  ...
}:
{
  flake-file.inputs.impermanence.url = "github:nix-community/impermanence";

  den.aspects.system.impermanence = {
    includes = [
      den.aspects.system.impermanence.collect
      den.aspects.system.impermanence.rollback-zfs
      den.aspects.system.impermanence.rollback-btrfs
    ];

    persist.files = [
      "/etc/ssh/ssh_host_ed25519_key"
      "/etc/ssh/ssh_host_ed25519_key.pub"
    ];

    settings.wipeRootOnBoot = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Roll the root dataset back to its empty snapshot on boot";
    };

    nixos =
      { config, ... }:
      let
        credentialSecret = "/var/lib/systemd/credential.secret";
      in
      {
        imports = [
          inputs.impermanence.nixosModules.impermanence
          # The host's age key is read straight from /persist, not derived from its SSH host key.
          (
            { options, ... }:
            {
              config = lib.optionalAttrs (options ? sops) {
                sops.age = {
                  keyFile = "/persist/var/lib/sops-nix/key.txt";
                  sshKeyPaths = [ ];
                };
              };
            }
          )
        ];

        services.openssh.hostKeys = lib.mkForce [
          {
            path = "/etc/ssh/ssh_host_ed25519_key";
            type = "ed25519";
          }
        ];

        environment.persistence."/cache" = {
          enable = true;
          persistentStoragePath = "/cache";
          hideMounts = true;
          directories = [
            "/var/lib/nixos"
            "/var/log"
            "/var/tmp"
          ];
        };

        environment.persistence."/persist" = {
          enable = true;
          hideMounts = true;
          files = [
            "/etc/machine-id"
            credentialSecret
          ];
          directories = [ ];
        };

        # systemd refuses to use its credential key through impermanence's symlink (ELOOP).
        system.activationScripts.credential-secret = {
          deps = [ "createPersistentStorageDirs" ];
          text = ''
            if [ ! -e /persist${credentialSecret} ]; then
              mkdir -p /persist${dirOf credentialSecret}
              SYSTEMD_CREDENTIAL_SECRET=/persist${credentialSecret} \
                ${config.systemd.package}/bin/systemd-creds setup
            fi
            if [ -L ${credentialSecret} ]; then
              rm ${credentialSecret}
            fi
          '';
        };
        system.activationScripts.persist-files.deps = [ "credential-secret" ];
      };
  };
}
