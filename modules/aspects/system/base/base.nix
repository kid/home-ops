# Settings common to every NixOS host.
{ den, inputs, ... }:
{
  flake-file.inputs.srvos = {
    url = "github:nix-community/srvos";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.system.base.includes = [ den.aspects.system.determinate ];

  den.aspects.system.base.nixos =
    { config, lib, ... }:
    {
      imports = with inputs.srvos.nixosModules; [
        mixins-nix-experimental
        mixins-systemd-boot
        mixins-terminfo
      ];

      # Never bump: a host installed from a later release sets its own.
      system.stateVersion = lib.mkDefault "26.05";

      # The in-cluster CI runner can't add a substituter itself: the daemon doesn't trust it.
      nix.settings = lib.mkMerge [
        {
          extra-substituters = [ "https://kidibox.cachix.org" ];
          extra-trusted-public-keys = [ "kidibox.cachix.org-1:BN875x9JUW61souPxjf7eA5Uh2k3A1OSA1JIb/axGGE=" ];
        }
        # k3s-prd-0's store, which CI builds into; not on the host serving it.
        (lib.mkIf (!config.services.harmonia.cache.enable) {
          # Ahead of cache.nixos.org (40).
          extra-substituters = [ "http://k3s-prd-0.${den.networks.K3s.domain}:5000?priority=30" ];
          extra-trusted-public-keys = [
            (lib.trim (builtins.readFile ../../../../secrets/hosts/k3s-prd-0/harmonia-sign-key.pub))
          ];
          # Unreachable away from home: fail fast.
          connect-timeout = 5;
        })
      ];

      services.openssh.settings.KexAlgorithms = [
        "mlkem768x25519-sha256"
        "sntrup761x25519-sha512"
        "sntrup761x25519-sha512@openssh.com"
      ];
    };
}
