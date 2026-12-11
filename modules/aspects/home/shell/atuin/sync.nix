# Syncs shell.atuin through the cluster's LAN-only server; `atuin login` once per machine.
{ config, den, ... }:
{
  den.aspects.home.shell.atuin.sync = {
    includes = [ den.aspects.home.shell.atuin ];

    homeManager.programs.atuin.settings = {
      sync_address = "https://atuin.${config.den.clusters.prd.domain}";
      auto_sync = true;
      sync_frequency = "5m";
    };
  };
}
