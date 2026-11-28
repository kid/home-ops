# Atuin's shell history, synced through the cluster's LAN-only server
# (modules/aspects/kubernetes/atuin). Log in once per machine with
# `atuin login` (or `atuin register` the first time).
{ config, ... }:
{
  den.aspects.shell.atuin.homeManager = {
    programs.atuin = {
      enable = true;
      settings = {
        sync_address = "https://atuin.${config.den.clusters.prd.domain}";
        auto_sync = true;
        sync_frequency = "5m";
      };
    };
  };
}
