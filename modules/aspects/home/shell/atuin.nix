# Atuin's shell history, synced through the cluster's LAN-only server
# (modules/aspects/kubernetes/atuin). Log in once per machine with
# `atuin login` (or `atuin register` the first time). Its daemon also captures
# the coding agents' sessions as threads, synced like the history, and every
# agent with enableMcpIntegration (modules/aspects/home/ai) gets `atuin mcp`
# to search both. The agents' hooks record the commands they run into the
# history, tagged with the agent: declared here, since `atuin hook install`
# can't write home-manager's read-only settings files.
{ config, ... }:
let
  syncAddress = "https://atuin.${config.den.clusters.prd.domain}";
in
{
  den.aspects.shell.atuin.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      atuin = config.programs.atuin.package;
      hookCommand = agent: "${lib.getExe atuin} hook ${agent}";
      # What `atuin hook install` adds for Claude Code and Codex.
      bashHook = agent: [
        {
          matcher = "^Bash$";
          hooks = [
            {
              type = "command";
              command = hookCommand agent;
            }
          ];
        }
      ];
      # Codex runs a hook from hooks.json only once trusted in config.toml, by
      # the hash atuin computes for it
      # (crates/atuin-common/src/harnesstools/codex/hook_trust.rs).
      codexTrust =
        event:
        lib.nameValuePair "${config.home.homeDirectory}/.codex/hooks.json:${event}:0:0" {
          trusted_hash =
            builtins.toJSON {
              event_name = event;
              hooks = [
                {
                  async = false;
                  command = hookCommand "codex";
                  timeout = 600;
                  type = "command";
                }
              ];
              matcher = "^Bash$";
            }
            |> builtins.hashString "sha256"
            |> (hash: "sha256:${hash}");
        };
      # The extension `atuin hook install` writes for omp, which loads one
      # instead of running a hook command.
      ompExtension = pkgs.runCommand "atuin-omp-extension" { nativeBuildInputs = [ atuin ]; } ''
        export HOME=$TMPDIR
        atuin hook install omp
        install -Dm644 $HOME/.omp/agent/extensions/atuin.ts $out
      '';
    in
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
          threads = {
            capture = true;
            # Enter resumes the thread in its own agent; Ctrl-X still forks.
            resume_chooser = false;
          };
        };
      };

      # Atuin owns Ctrl-R; home-manager warns when fzf binds it too.
      programs.fzf.historyWidget.command = "";

      # Ctrl-T opens the threads picker (`atuin threads resume`), and fzf's
      # file widget moves from Ctrl-T to Ctrl-F. 18.24's `--bind-ai-resume`
      # binds Ctrl-] instead, so bind the widgets that `atuin init` defines,
      # after fzf's key-bindings.zsh has bound Ctrl-T.
      programs.zsh.initContent = lib.mkAfter ''
        if [[ $options[zle] = on ]]; then
          bindkey -M emacs '^T' atuin-ai-resume
          bindkey -M viins '^T' atuin-ai-resume-viins
          bindkey -M vicmd '^T' atuin-ai-resume-vicmd
          bindkey -M emacs '^F' fzf-file-widget
          bindkey -M viins '^F' fzf-file-widget
          bindkey -M vicmd '^F' fzf-file-widget
        fi
      '';

      programs.mcp = {
        enable = true;
        servers.atuin = {
          command = lib.getExe config.programs.atuin.package;
          args = [ "mcp" ];
        };
      };

      programs.claude-code.settings.hooks = lib.genAttrs [
        "PreToolUse"
        "PostToolUse"
        "PostToolUseFailure"
      ] (_: bashHook "claude-code");

      programs.codex = {
        hooks = lib.genAttrs [ "PreToolUse" "PostToolUse" ] (_: bashHook "codex");
        settings.hooks.state = lib.listToAttrs [
          (codexTrust "pre_tool_use")
          (codexTrust "post_tool_use")
        ];
      };

      home.file.".omp/agent/extensions/atuin.ts".source = ompExtension;
    };
}
