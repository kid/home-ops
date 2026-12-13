# Atuin shell history, local unless shell.atuin.sync. For the coding agents, also
# thread capture, MCP and command hooks, declared here: Home Manager owns the
# agents' config files `atuin setup` would edit.
_: {
  den.aspects.home.shell.atuin.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # Keyed on the agents, not hasAspect: reading the user entity on the Mac
      # trips over `_module.args.user` being defined twice.
      withAgents =
        config.programs.claude-code.enable
        || config.programs.codex.enable
        || config.programs.omp.enable or false;
      atuin = config.programs.atuin.package;
      hookCommand = agent: "${lib.getExe atuin} hook ${agent}";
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
      # Codex runs a hooks.json hook only once trusted by its hash in config.toml.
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
      # omp loads an extension instead of a hook command; it needs the .ts name.
      ompExtension = pkgs.runCommand "atuin-omp-extension.ts" { nativeBuildInputs = [ atuin ]; } ''
        export HOME=$TMPDIR
        atuin setup --only --agent-history --agents omp
        install -Dm644 $HOME/.omp/agent/extensions/atuin.ts $out
      '';
    in
    lib.mkMerge [
      {
        programs.atuin = {
          enable = true;
          # Up arrow stays zsh's own history; Atuin is on Ctrl-R only.
          flags = [ "--disable-up-arrow" ];
          settings.auto_sync = lib.mkDefault false;
        };
      }
      (lib.mkIf withAgents {
        programs.atuin = {
          # Thread capture needs it.
          daemon.enable = true;
          settings = {
            threads = {
              capture = true;
              # Enter resumes in the thread's own agent; Ctrl-X still opens the chooser.
              resume_chooser = false;
            };
          };
        };

        # Ctrl-T opens the threads picker; bound after fzf's key-bindings.zsh binds Ctrl-T.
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
        home.file.".omp/agent/extensions/atuin.ts".source = ompExtension;
      })
    ];
}
