# Rex terminal multiplexer, with what `rex skill setup` would install into the
# coding agents: it can't write home-manager's read-only files. On macOS it
# installs the Homebrew cask; on Linux it installs Rex, its personal server
# (a systemd user service) and Rexia, whose palette Noctalia also renders on the
# Umbriel desktops.
{ inputs, den, ... }:
{
  # Track both without following nixpkgs, otherwise the binary caches miss.
  flake-file.inputs = {
    rex.url = "https://pkgs.superlogical.com/rex/nix/preview.tar.gz";
    rexia.url = "github:hackrdotsh/rexia";
  };

  den.aspects.home.rex = {
    darwin.homebrew.casks = [ "rex-app" ];

    # Rexia has no Darwin package, so only NixOS hosts trust its cache.
    nixos.nix.settings = {
      extra-substituters = [ "https://hackr.snowstead.com/rexia" ];
      extra-trusted-public-keys = [
        "snowstead-1-189-01a29cc9-9b94-7159-a6fb-5da51f637d88:jnFq/VmcVbV+rigVh/kJF512EIuFDtGVLwM9pPwzLUI="
      ];
    };

    homeManager =
      {
        config,
        host,
        lib,
        pkgs,
        ...
      }:
      let
        rexia = inputs.rexia.packages.${pkgs.stdenv.hostPlatform.system}.default;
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
        imports = [ inputs.rex.homeManagerModules.default ];

        services.rex.enable = lib.mkIf pkgs.stdenv.hostPlatform.isLinux true;
        programs.rex.enable = lib.mkIf pkgs.stdenv.hostPlatform.isLinux true;

        home.packages = lib.optionals pkgs.stdenv.hostPlatform.isLinux [ rexia ];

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
      }
      // lib.optionalAttrs (host.hasAspect den.aspects.desktop.umbriel) {
        programs.noctalia.settings.theme.templates.user.rexia = {
          enabled = true;
          input_path = "${rexia}/share/rexia/noctalia/rexia.toml";
          output_path = "~/.config/rexia/noctalia.toml";
        };
      };
  };
}
