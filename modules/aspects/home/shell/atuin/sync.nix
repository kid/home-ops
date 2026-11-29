# Syncs shell.atuin's history (and threads) through the cluster's LAN-only
# server (modules/aspects/kubernetes/atuin). Host-included by the machines
# that reach it; log in once per machine with `atuin login` (or
# `atuin register` the first time).
{ config, den, ... }:
{
  den.aspects.shell.atuin.sync = {
    includes = [ den.aspects.shell.atuin ];

    homeManager.programs.atuin.settings = {
      sync_address = "https://atuin.${config.den.clusters.prd.domain}";
      auto_sync = true;
      sync_frequency = "5m";
    };
  };
}
