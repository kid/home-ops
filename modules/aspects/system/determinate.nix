# Determinate Nix on every host: the daemon and Nix from its flake on NixOS, nix-darwin compatibility on the Mac.
{ inputs, ... }:
{
  # No nixpkgs follows: Determinate recommends against it (FlakeHub Cache misses).
  flake-file.inputs.determinate.url = "https://flakehub.com/f/DeterminateSystems/determinate/3";

  den.aspects.system.determinate = {
    nixos = {
      imports = [ inputs.determinate.nixosModules.default ];

      # Determinate points it at nixpkgs-weekly; keep `nixpkgs#` the host's own nixpkgs.
      nix.registry.nixpkgs.flake = inputs.nixpkgs;

      # Determinate Nixd writes /etc/nix/nix.conf when it starts, so start it at boot:
      # until then a rolled-back root has none, and nix ignores nix.custom.conf.
      systemd.services.nix-daemon.wantedBy = [ "multi-user.target" ];
    };

    darwin =
      { config, lib, ... }:
      {
        imports = [ inputs.determinate.darwinModules.default ];

        # The installer's comment-only file; anything else aborts activation.
        environment.etc."nix/nix.custom.conf".knownSha256Hashes = [
          "6787fade1cf934f82db554e78e1fc788705c2c5257fddf9b59bdd963ca6fec63"
          "3bd68ef979a42070a44f8d82c205cfd8e8cca425d91253ec2c10a88179bb34aa"
        ];

        # srvos enables this unconditionally; nix-darwin asserts it needs nix.enable.
        nix.optimise.automatic = lib.mkIf (!config.nix.enable) false;
      };
  };
}
