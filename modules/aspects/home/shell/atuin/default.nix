# Atuin's shell history for every user (profiles.cli), kept local: auto_sync
# is off unless shell.atuin.sync turns it on. With the coding agents of the
# `ai` aspect, its daemon also captures their sessions as threads, they get
# `atuin mcp` to search both, and their hooks record the commands they run
# into the history, tagged with the agent: declared here, since
# `atuin hook install` can't write home-manager's read-only settings files.
_: {
  den.aspects.shell.atuin.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # Daemon, threads, MCP, hooks and the threads picker are for the coding
      # agents; elsewhere (servers) Atuin only keeps the shell history. Keyed
      # on the agents the `ai` aspect enables rather than on hasAspect: `ai`
      # is user-included on the Mac, and reading the user entity there trips
      # over its `_module.args.user` being defined twice
      # (modules/den/schema/users.nix).
      withAgents =
        config.programs.claude-code.enable
        || config.programs.codex.enable
        || config.programs.omp.enable or false;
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
      # instead of running a hook command. omp parses it at its resolved store
      # path and enables TypeScript by extension, so the name ends in .ts.
      ompExtension = pkgs.runCommand "atuin-omp-extension.ts" { nativeBuildInputs = [ atuin ]; } ''
        export HOME=$TMPDIR
        atuin hook install omp
        install -Dm644 $HOME/.omp/agent/extensions/atuin.ts $out
      '';
    in
    lib.mkMerge [
      {
        programs.atuin = {
          enable = true;
          settings.auto_sync = lib.mkDefault false;
        };
      }
      (lib.mkIf withAgents {
        programs.atuin = {
          # Thread capture needs it.
          daemon.enable = true;
          settings = {
            # nixpkgs' 18.24 reads `capture`; 18.25 renamed it `enabled` and
            # still reads `capture`.
            threads = {
              capture = true;
              # Enter resumes the thread in its own agent; Ctrl-X still opens
              # the chooser, with the fork selected.
              resume_chooser = false;
            };
          };
        };

        # home-manager puts the daemon's socket in xdg.dataHome on darwin, which
        # Atuin doesn't create where it keeps its data in the legacy ~/.atuin:
        # without it the launchd agent fails to listen and keeps restarting.
        home.activation.atuinDaemonSocketDir = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin (
          lib.hm.dag.entryAfter [ "writeBoundary" ] ''
            run mkdir -p ${lib.escapeShellArg (dirOf config.programs.atuin.settings.daemon.socket_path)}
          ''
        );

        # Ctrl-T opens the threads picker (`atuin threads resume`); shell.fzf
        # moves fzf's file widget to Ctrl-F. 18.24's `--bind-ai-resume` binds
        # Ctrl-] instead, so bind the widgets that `atuin init` defines, after
        # fzf's key-bindings.zsh has bound Ctrl-T.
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
