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
      # A null matcher runs on every event: prompts and stops have none.
      hook = agent: matcher: [
        (
          {
            hooks = [
              {
                type = "command";
                command = hookCommand agent;
              }
            ];
          }
          // lib.optionalAttrs (matcher != null) { inherit matcher; }
        )
      ];
      # Thread messaging registers a turn at each prompt, delivers at its tool
      # hooks and Stop, and closes at SessionStart; the matchers are `atuin setup`'s.
      claudeHooks = {
        SessionStart = ".*";
        UserPromptSubmit = null;
        PreToolUse = "^(Bash|Edit|Write|MultiEdit|NotebookEdit)$";
        PostToolUse = "^(Bash|Edit|Write|MultiEdit|NotebookEdit)$";
        PostToolUseFailure = "^Bash$";
        Stop = null;
      };
      # No SessionStart: home.rex holds Codex's session_start:0:0 trust slot on
      # the Mac, and a prompt replaces a session's turn anyway.
      codexHooks = {
        UserPromptSubmit = null;
        PreToolUse = ".*";
        PostToolUse = ".*";
        Stop = null;
      };
      # Codex runs a hooks.json hook only once trusted by its hash in config.toml,
      # keyed on the event's snake_case name.
      codexTrust =
        event: matcher:
        let
          name =
            event
            |> lib.stringToCharacters
            |> lib.concatMapStrings (c: if lib.toLower c != c then "_${lib.toLower c}" else c)
            |> lib.removePrefix "_";
        in
        lib.nameValuePair "${config.home.homeDirectory}/.codex/hooks.json:${name}:0:0" {
          trusted_hash =
            {
              event_name = name;
              hooks = [
                {
                  async = false;
                  command = hookCommand "codex";
                  timeout = 600;
                  type = "command";
                }
              ];
            }
            // lib.optionalAttrs (matcher != null) { inherit matcher; }
            |> builtins.toJSON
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
          package = pkgs.callPackage ../../../../../pkgs/atuin/package.nix { };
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
              # Live Claude Code and Codex turns can message each other over atuin mcp.
              messaging = true;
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

        programs.claude-code.settings.hooks = lib.mapAttrs (_: hook "claude-code") claudeHooks;

        programs.codex = {
          hooks = lib.mapAttrs (_: hook "codex") codexHooks;
          settings.hooks.state = codexHooks |> lib.mapAttrsToList codexTrust |> lib.listToAttrs;
        };
        home.file.".omp/agent/extensions/atuin.ts".source = ompExtension;
      })
    ];
}
