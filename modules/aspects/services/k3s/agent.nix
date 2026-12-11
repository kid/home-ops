# k3s agent (worker) aspect.
{
  config,
  den,
  lib,
  ...
}:
let
  inherit (config.den) devices;
in
{
  den.aspects.services.k3s.agent = {
    settings.serverHost = lib.mkOption {
      type = lib.types.str;
      description = "den.hosts name of the k3s server this agent joins";
    };

    includes = [
      den.aspects.services.k3s.containerd
      den.aspects.services.k3s.node-base
      den.aspects.services.k3s.token
    ];

    k3s-nodes =
      { host, ... }:
      {
        hostname = host.name;
        inherit (devices.${host.name}) address;
        role = "agent";
        cluster = host.settings.services.k3s.clusterName;
      };

    nixos =
      { host, ... }:
      {
        services.k3s = {
          enable = true;
          role = "agent";
          serverAddr = "https://${devices.${host.settings.services.k3s.agent.serverHost}.address}:6443";
          extraFlags = [
            # Bare path, not unix://…, see k3s.nix.
            "--container-runtime-endpoint=/run/containerd/containerd.sock"
            "--node-ip=${devices.${host.name}.address}"
          ];
        };
      };
  };
}
