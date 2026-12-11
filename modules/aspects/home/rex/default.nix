# Rex terminal multiplexer, with what `rex skill setup` would install into the
# coding agents: it can't write home-manager's read-only files.
_: {
  den.aspects.home.rex = {
    darwin.homebrew.casks = [ "rex-app" ];

    homeManager =
      { config, ... }:
      let
        # Byte for byte what `rex skill setup` writes, so `rex skill status` recognizes it.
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
            # Codex trusts a hooks.json hook by the hash of its normalized identity.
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
