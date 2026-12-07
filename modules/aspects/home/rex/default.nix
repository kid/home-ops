# Rex, the terminal multiplexer (superlogical.com/rex), from its Homebrew cask,
# with what `rex skill setup` installs into the coding agents of the `ai`
# aspect, declared here since that command can't write home-manager's
# read-only files: its skill (a stub deferring to `rex __internal skill`, so it
# follows the installed Rex version) in ~/.claude/skills and in the shared
# ~/.agents/skills that Codex and omp read, and its SessionStart hook, which
# gives the agent its Rex context, in Claude Code and Codex, and in omp through
# an extension running the same command (Rex has no hook for omp).
_: {
  den.aspects.rex = {
    darwin.homebrew.casks = [ "rex-app" ];

    homeManager =
      { config, ... }:
      let
        # What `rex skill setup` writes, byte for byte, so `rex skill status`
        # recognizes it as its own.
        hook = agent: {
          type = "command";
          command = "/bin/sh -c 'rex __internal session-start --agent ${agent} 2>/dev/null || true'";
          timeout = 5;
        };
        codexHook = hook "codex" // {
          statusMessage = "Loading Rex terminal context";
        };
      in
      {
        home.file = {
          ".agents/skills/rex".source = ./skill;
          ".omp/agent/extensions/rex.ts".source = ./omp-extension.ts;
        };

        programs = {
          claude-code = {
            skills.rex = ./skill;
            settings.hooks.SessionStart = [ { hooks = [ (hook "claude") ]; } ];
          };

          codex = {
            hooks.SessionStart = [ { hooks = [ codexHook ]; } ];
            # Codex runs a hooks.json hook only once trusted, by the hash of
            # its normalized identity (codex-rs/hooks/src/engine/discovery.rs
            # hook_hash: keys sorted, no matcher, `async` defaulted).
            settings.hooks.state."${config.home.homeDirectory}/.codex/hooks.json:session_start:0:0".trusted_hash =
              builtins.toJSON {
                event_name = "session_start";
                hooks = [ (codexHook // { async = false; }) ];
              }
              |> builtins.hashString "sha256"
              |> (hash: "sha256:${hash}");
          };
        };
      };
  };
}
