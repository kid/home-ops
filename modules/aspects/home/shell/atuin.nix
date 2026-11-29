# Atuin's shell history, synced through the cluster's LAN-only server
# (modules/aspects/kubernetes/atuin). Log in once per machine with
# `atuin login` (or `atuin register` the first time). Its daemon also captures
# the coding agents' sessions as threads, synced like the history, and every
# agent with enableMcpIntegration (modules/aspects/home/ai) gets `atuin mcp`
# to search both.
{ config, ... }:
let
  syncAddress = "https://atuin.${config.den.clusters.prd.domain}";
in
{
  den.aspects.shell.atuin.homeManager =
    { config, lib, ... }:
    {
      programs.atuin = {
        enable = true;
        # Thread capture needs it.
        daemon.enable = true;
        settings = {
          sync_address = syncAddress;
          auto_sync = true;
          sync_frequency = "5m";
          # nixpkgs' 18.24 reads `capture`; 18.25 renamed it `enabled` and
          # still reads `capture`.
          threads.capture = true;
        };
      };

      # Ctrl-T opens the threads picker (`atuin threads resume`). 18.24's
      # `--bind-ai-resume` binds Ctrl-] instead, so bind the widgets that
      # `atuin init` defines. After everything else: fzf's key-bindings.zsh
      # also claims Ctrl-T (its file widget).
      programs.zsh.initContent = lib.mkAfter ''
        if [[ $options[zle] = on ]]; then
          bindkey -M emacs '^T' atuin-ai-resume
          bindkey -M viins '^T' atuin-ai-resume-viins
          bindkey -M vicmd '^T' atuin-ai-resume-vicmd
        fi
      '';

      programs.mcp = {
        enable = true;
        servers.atuin = {
          command = lib.getExe config.programs.atuin.package;
          args = [ "mcp" ];
        };
      };
    };
}
