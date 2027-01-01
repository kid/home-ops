# Coding agents (claude-code, codex, omp) with shared context, LSPs and the numtide cache,
# plus the omp software factory (./factory): a skill and the omp-factory command, which runs
# its six agents as omp sessions in Rex blocks.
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
      { lib, pkgs, ... }:
      let
        llmAgents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};
        lsp = {
          typescript = lib.getExe pkgs.typescript-language-server;
          go = lib.getExe pkgs.gopls;
          nix = lib.getExe pkgs.nixd;
        };
        factory = pkgs.writeShellApplication {
          name = "omp-factory";
          runtimeInputs = [ pkgs.python3 ];
          text = ''exec python3 ${
            lib.fileset.toSource {
              root = ./factory;
              fileset = lib.fileset.unions [
                ./factory/factory.py
                ./factory/agent-settings.yml
                ./factory/agents
              ];
            }
          }/factory.py "$@"'';
        };
      in
      {
        imports = [ ./_omp.nix ];

        home.packages = [
          llmAgents.ccusage
          factory
        ]
        ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [ llmAgents.claude-desktop ];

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
