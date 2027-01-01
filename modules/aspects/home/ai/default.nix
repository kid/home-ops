# Coding agents (claude-code, codex, omp) with shared context, LSPs and the numtide cache,
# plus the software factory (./factory): a skill for omp and Claude Code and the omp-factory
# command, which starts its agents as Claude Code workers through rex-pack.
{ inputs, ... }:
{
  flake-file.inputs.llm-agents.url = "github:numtide/llm-agents.nix";

  den.aspects.home.ai = {
    os = {
      nix.settings = {
        extra-substituters = [ "https://cache.numtide.com" ];
        extra-trusted-public-keys = [
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        ];
      };
    };

    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      let
        llmAgents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
        lsp = {
          typescript = lib.getExe pkgs.typescript-language-server;
          go = lib.getExe pkgs.gopls;
          nix = lib.getExe pkgs.nixd;
        };
        rexPack = pkgs.callPackage ../../../../pkgs/rex-pack/package.nix { };
        rexPackSkill = "${rexPack}/lib/node_modules/rex-pack/skills/rex-pack";
        factorySource = lib.fileset.toSource {
          root = ./factory;
          fileset = lib.fileset.unions [
            ./factory/factory.py
            ./factory/agents
          ];
        };
        factory = pkgs.writeShellApplication {
          name = "omp-factory";
          runtimeInputs = [ pkgs.python3 ];
          text = ''exec python3 ${factorySource}/factory.py "$@"'';
        };
      in
      {
        imports = [ ./_omp.nix ];

        home.packages = [
          llmAgents.ccusage
          factory
          rexPack
        ]
        ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ llmAgents.claude-desktop ];

        home.file.".agents/skills/rex-pack".source = rexPackSkill;

        # The factory's Claude Code workers get their own config: without your
        # hooks (Atuin would record every worker as a thread, Rex would have it
        # rename your session) and without the home-assistant MCP server.
        # Sign in once: `CLAUDE_CONFIG_DIR=~/.config/claude-factory claude`.
        # Each worker writes its output to the job folder, outside its own folder.
        xdg.configFile."claude-factory/settings.json".text = builtins.toJSON {
          disabledMcpjsonServers = [ "home-assistant" ];
          permissions = {
            additionalDirectories = [ "${config.xdg.stateHome}/omp-factory" ];
            deny = [ "mcp__home-assistant" ];
          };
        };

        # omp uses pi's session format.
        home.file.".claude/ccusage.json".text = builtins.toJSON {
          "$schema" = "https://ccusage.com/config-schema.json";
          pi.stores = [
            {
              name = "omp";
              path = "~/.omp/agent/sessions";
            }
          ];
        };

        programs = lib.mkMerge [
          (lib.genAttrs
            [
              "claude-code"
              "codex"
              "omp"
            ]
            (name: {
              enable = true;
              enableMcpIntegration = true;
              package = llmAgents.${name};
              context = builtins.readFile ./agents.md;
            })
          )
          {
            tmux.enable = true;

            claude-code = {
              skills = {
                factory = ./factory/SKILL.md;
                rex-pack = rexPackSkill;
              };

              settings = {
                editorMode = "vim";
                theme = "dark-ansi";
                env = {
                  CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = 1;
                };
                outputStyle = "ASD-STE100";
              };

              outputStyles.ASD-STE100 = ./asd-ste100.md;

              lspServers = {
                typescript = {
                  command = lsp.typescript;
                  args = [ "--stdio" ];
                  extensionToLanguage = {
                    ".ts" = "typescript";
                    ".mts" = "typescript";
                    ".cts" = "typescript";
                    ".tsx" = "typescriptreact";
                    ".js" = "javascript";
                    ".mjs" = "javascript";
                    ".cjs" = "javascript";
                    ".jsx" = "javascriptreact";
                  };
                };

                go = {
                  command = lsp.go;
                  args = [ "serve" ];
                  extensionToLanguage = {
                    ".go" = "go";
                  };
                };

                nix = {
                  command = lsp.nix;
                  extensionToLanguage = {
                    ".nix" = "nix";
                  };
                };
              };
            };

            codex.settings.tui.terminal_title = [
              "activity"
              "project"
              "thread-title"
              "git-branch"
              "context-remaining"
            ];

            omp = {
              settings = {
                advisor.enabled = true;
                astGrep.enabled = true;
                completion.notify = "off";
                composer.shape = "borderless";
                dev.autoqaConsent = "denied";
                github.enabled = true;
                memory.backend = "mnemopi";
                mnemopi.scoping = "global";
                modelRoles = {
                  default = "anthropic/claude-opus-5-5:medium";
                  smol = lib.mkDefault "anthropic/claude-haiku-5-5";
                  advisor = lib.mkDefault "anthropic/claude-sonnet-5-5:medium";
                };
                theme = {
                  dark = "dark-gruvbox";
                  light = "light-gruvbox";
                };
                symbolPreset = "nerd";
                # Subscription usage only on the Linux desktops.
                statusLine = {
                  preset = "custom";
                  compactThinkingLevel = false;
                  leftSegments = [
                    "vim"
                    "model"
                    "mode"
                    "path"
                    "git"
                  ];
                  rightSegments = lib.optionals pkgs.stdenv.hostPlatform.isLinux [ "usage" ] ++ [
                    "token_total"
                    "cost"
                    "context_pct"
                  ];
                };
                tui = {
                  vimMode = true;
                  vimModeDisplay = "icon";
                };
              };

              skills.factory = ./factory/SKILL.md;

              lspServers = {
                typescript-language-server.command = lsp.typescript;
                gopls.command = lsp.go;
                nixd.command = lsp.nix;
              };
            };
          }
        ];
      };
  };
}
