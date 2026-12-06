# Docker: the daemon on NixOS, docker CLI and colima on the Mac.
_: {
  den.aspects.dev.docker = {
    # TODO: add user to docker group

    persist.directories = [ "/var/lib/docker" ];

    nixos = {
      virtualisation.docker.enable = true;
    };

    darwin =
      { pkgs, ... }:
      {
        environment.systemPackages = with pkgs; [
          docker
          colima
        ];
      };
  };
}
