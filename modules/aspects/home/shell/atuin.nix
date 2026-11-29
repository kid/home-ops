# Atuin's shell history, synced through the cluster's LAN-only server
# (modules/aspects/kubernetes/atuin). Log in once per machine with
# `atuin login` (or `atuin register` the first time). Its daemon also captures
# the coding agents' sessions as threads, synced like the history, and every
# agent with enableMcpIntegration (modules/aspects/home/ai) gets `atuin mcp`
# to search both. The agents' hooks record the commands they run into the
# history, tagged with the agent: declared here, since `atuin hook install`
# can't write home-manager's read-only settings files.
{ config, inputs, ... }:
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
      # The extensions `atuin hook install` writes for the agents that load
      # one instead. opencode's depends on its major version.
      extensions =
        pkgs.runCommand "atuin-agent-extensions"
          {
            nativeBuildInputs = [
              atuin
              inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.opencode
            ];
          }
          ''
            export HOME=$TMPDIR XDG_CONFIG_HOME=$TMPDIR/.config
            for agent in pi omp opencode; do
              atuin hook install $agent
            done
            install -Dm644 $HOME/.pi/agent/extensions/atuin.ts $out/pi.ts
            install -Dm644 $HOME/.omp/agent/extensions/atuin.ts $out/omp.ts
            install -Dm644 $XDG_CONFIG_HOME/opencode/plugins/atuin.ts $out/opencode.ts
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

      home.file = {
        ".pi/agent/extensions/atuin.ts".source = "${extensions}/pi.ts";
        ".omp/agent/extensions/atuin.ts".source = "${extensions}/omp.ts";
      };
      xdg.configFile."opencode/plugins/atuin.ts".source = "${extensions}/opencode.ts";
    };
}
