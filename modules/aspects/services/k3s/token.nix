# The cluster's join token, from sops. It holds the bare secret, not a
# `K10<ca-hash>::…` token: a rebuilt server has a new CA.
{ inputs, ... }:
{
  den.aspects.services.k3s.token.nixos =
    { host, config, ... }:
    let
      inherit (host.settings.services.k3s) clusterName;
    in
    {
      imports = [ inputs.sops-nix.nixosModules.sops ];

      sops.secrets.k3s-token = {
        sopsFile = ../../../../secrets/clusters/${clusterName}/k3s-token.sops;
        format = "binary";
      };

      services.k3s.tokenFile = config.sops.secrets.k3s-token.path;

      # Only exists with sops.useSystemdActivation; a no-op otherwise.
      systemd.services.k3s = {
        after = [ "sops-install-secrets.service" ];
        wants = [ "sops-install-secrets.service" ];
      };
    };
}
