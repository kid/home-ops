# Umbriel compositor session with the Noctalia shell, the Luciole file manager, keybinds and stylix-mapped colours.
{ inputs, den, ... }:
{
  # Track the cachix branches without following nixpkgs, otherwise the binary caches miss.
  flake-file.inputs = {
    umbriel.url = "github:noctalia-dev/umbriel/cachix";
    noctalia.url = "github:noctalia-dev/noctalia/cachix";
    luciole.url = "github:noctalia-dev/luciole/cachix";
  };

  den.aspects.desktop.umbriel = {
    includes = [
      den.aspects.desktop.wayland
      den.aspects.desktop.kwallet
    ];

    nixos = {
      imports = [ inputs.umbriel.nixosModules.default ];

      programs.umbriel.enable = true;
      services.displayManager.defaultSession = "umbriel";
      services.upower.enable = true;
      # Luciole's Trash and remote folders (sftp, smb, WebDAV) go through GVfs.
      services.gvfs.enable = true;

      nix.settings = {
        extra-substituters = [
          "https://umbriel.cachix.org"
          "https://noctalia.cachix.org"
        ];
        extra-trusted-public-keys = [
          "umbriel.cachix.org-1:JfNq/2yg2S6D6z4Z2dVSZrZlDPQTKtexB6GAVLD98nw="
          "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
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
        layoutToggle = pkgs.writeShellApplication {
          name = "umbriel-layout-toggle";
          runtimeInputs = [
            config.programs.umbriel.package
            config.programs.noctalia.package
            pkgs.jq
          ];
          text = ''
            umbriel msg workspace-set-layout toggle
            layout=$(umbriel workspaces --json | jq -r '.[] | select(.focused) | .layout')
            case "$layout" in
              scrolling) icon="layout-columns" ;;
              dwindle) icon="layout-grid" ;;
              master) icon="layout-sidebar" ;;
              *) icon="stack-2" ;;
            esac
            noctalia msg osd-show "$icon" "$layout"
          '';
        };
      in
      {
        imports = [
          inputs.umbriel.homeModules.default
          inputs.noctalia.homeModules.default
          inputs.luciole.homeModules.default
        ];

        # Theme comes from stylix's noctalia target; started by umbriel's autostart, not systemd,
        # so it does not show up inside Plasma.
        programs.noctalia = {
          enable = true;
          settings = {
            # Umbriel has no polkit agent of its own; without one, 1Password system unlock fails instantly.
            shell.polkit_agent = true;
            wallpaper.enabled = true;
            # Writes ~/.config/luciole/colors.toml from the stylix palette; Luciole reloads it live.
            theme.templates = {
              enable_builtin_templates = true;
              builtin_ids = [ "luciole" ];
            };
            idle.behavior = {
              lock = {
                timeout = 600;
                action = "lock";
              };
              screen-off = {
                timeout = 660;
                action = "screen_off";
              };
            };
            # Telegram plays its own notification sound; skip Noctalia's freedesktop chime on top.
            notification.filter.telegram = {
              enabled = true;
              match = "telegram";
              play_sound = false;
            };
          };
        };

        programs.luciole.enable = true;

        programs.umbriel = {
          enable = true;
          settings = {
            include.optional.files = [ "~/.config/umbriel/local.toml" ];
            # Telegram starts through XDG autostart (den.aspects.desktop.xdg); ZapZap starts here because
            # its first-run setup deletes its XDG autostart entry. Both land hidden in their scratchpad.
            # 1Password autostarts --silent to the tray and floats when it shows a window.
            general.autostart = [
              "noctalia"
              "zapzap"
              # Hands the login password from pam_kwallet to ksecretd so kdewallet opens.
              "${pkgs.kdePackages.kwallet-pam}/libexec/pam_kwallet_init"
            ];
            # Notification clicks: Telegram and Firefox activate with their own seatless token,
            # which Umbriel only marks urgent unless this is on.
            general.focus_on_activate = true;
            layout = {
              mode = lib.mkDefault "scrolling";
              extent_presets = [
                0.333
                0.5
                0.667
              ];
              scrolling.default_extent_fraction = 0.5;
            };
            input.keyboard.numlock_toggle = true;
            appearance = {
              prefer_no_csd = true;
              border_width = 2;
              corner_radius = 10;
              blur = {
                enabled = true;
                optimized = true;
                passes = 2;
                radius = 3;
                noise = 0.02;
                brightness = 0.9;
                contrast = 0.9;
                saturation = 1.1;
              };
              # Only WezTerm has a bar (window_rule below), so it uses the terminal's font family, in its
              # strictly monospaced Nerd Font variant: in stylix's "Propo" some braille glyphs are narrower,
              # so spinners in a title (omp) make it jitter.
              title_bar.font = "JetBrainsMono Nerd Font Mono Bold ${toString config.stylix.fonts.sizes.desktop}";
            };
            # Stylix has no Umbriel target: map the base16 palette manually.
            colors = with config.lib.stylix.colors.withHashtag; {
              background = base00;
              text_primary = base05;
              text_muted = base04;
              accent_primary = base0D;
              accent_secondary = base0A;
              warning = base0A;
              error = base08;
              backdrop = base00;
              border = {
                focused = base0D;
                unfocused = base02;
                outer = base01;
              };
              overview.badge = base0D;
              tab_bar = {
                background = base01;
                text = base04;
                active = base0D;
                active_text = base00;
                active_unfocused = base02;
                active_unfocused_text = base05;
                urgent = base08;
                urgent_text = base00;
              };
              title_bar = {
                background = base01;
                background_unfocused = base00;
                # base0C is the aqua omp's dark-gruvbox theme uses for the status line path.
                text = base0C;
                text_unfocused = base04;
                close = base08;
                close_glyph = base00;
                close_glyph_hover = base00;
                maximize = base0D;
                maximize_glyph = base00;
                maximize_glyph_hover = base00;
                minimize = base0A;
                minimize_glyph = base00;
                minimize_glyph_hover = base00;
              };
            };
            # Naming any scratchpad drops the implicit "default" one, hence "scratch".
            scratchpad = [
              { name = "scratch"; }
              {
                name = "chat";
                # Tiled so its apps sit side by side; the centred strip of two 0.4 columns leaves a 10%
                # margin on each side, and the struts leave a matching vertical margin.
                layout = {
                  mode = "scrolling";
                  struts = {
                    top = 100;
                    bottom = 100;
                  };
                };
              }
            ];
            window_rule = [
              {
                blur = true;
                blur_optimized = true;
              }
              {
                match.app_id = "^dev.noctalia.Noctalia$";
                default_floating = true;
                default_floating_size_px = {
                  width = 1020;
                  height = 900;
                };
              }
              {
                # Server-side title bar on the terminal only; appearance.title_bar.mode stays "off".
                match.app_id = "^org\\.wezfurlong\\.wezterm$";
                title_bar = "on";
              }
              {
                match.app_id = [
                  "^org\\.telegram\\.desktop$"
                  "^com\\.rtosta\\.zapzap$"
                ];
                default_scratchpad = "chat";
                default_scrolling_extent = 0.4;
              }
              {
                # Quick Access shares the app id and must stay a normal popup.
                match = {
                  app_id = "^com\\.onepassword\\.OnePassword$";
                  title = "^(?!Quick Access)";
                };
                default_floating = true;
                # Open/activation (e.g. an `op` authorization prompt) must surface the window,
                # including above a fullscreen game.
                default_focused = true;
                default_floating_size = {
                  width = 0.8;
                  height = 0.8;
                };
              }
              {
                match.app_id = [
                  "^steam$"
                  "^steam_app_"
                ];
                # Workspace "0" is the last entry of the fixed per-output lists
                # (modules/fleet/hosts/vulkan/default.nix, modules/fleet/hosts/fw13.nix).
                default_workspace = "0";
              }
            ];
            layer_rule = [
              {
                match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd)$";
                blur = true;
                blur_ignore_alpha = 0.6;
                blur_optimized = false;
              }
            ];
            # Mirrors the neovim layout one layer up: C-hjkl focus, C-w hjkl swap, A-hjkl resize.
            # No bare "Mod" bind: it would fire when xremap swallows Super+Return/B.
            keybinds =
              let
                noctalia = cmd: "spawn noctalia msg ${cmd}";
                once = action: {
                  inherit action;
                  repeat = false;
                };
                locked = action: {
                  inherit action;
                  allow_when_locked = true;
                };
                ws = lib.listToAttrs (
                  lib.concatMap (
                    n:
                    let
                      s = toString n;
                    in
                    [
                      (lib.nameValuePair "Mod+${s}" "workspace-switch ${s}")
                      (lib.nameValuePair "Mod+Shift+${s}" "window-move-to-workspace ${s}")
                    ]
                  ) (lib.range 1 9)
                );
              in
              ws
              // {
                "Mod+0" = "workspace-switch --name 0";
                "Mod+Shift+0" = "window-move-to-workspace --name 0";
                # Apps: same keys as xremap, fallback when xremap is not running
                "Mod+Return" = once "spawn wezterm";
                "Mod+B" = once "spawn firefox";
                "Mod+Shift+B" = once "spawn firefox --private-window";
                # Shell
                "Mod+Space" = once (noctalia "panel-toggle launcher");
                "Mod+V" = once (noctalia "panel-toggle clipboard");
                "Mod+N" = once (noctalia "panel-toggle control-center");
                "Mod+Escape" = once (noctalia "panel-toggle session");
                "Mod+Ctrl+Escape" = once (noctalia "session lock");
                "Mod+Shift+Escape" = {
                  action = "shortcuts-inhibit-toggle";
                  allow_when_inhibited = true;
                  repeat = false;
                };
                "Mod+Slash" = once "cheatsheet-toggle";
                "Alt+Tab" = noctalia "window-switcher hold";
                "Alt+Shift+Tab" = noctalia "window-switcher hold reverse";
                "Print" = once (noctalia "screenshot-region");
                "Shift+Print" = once (noctalia "screenshot-fullscreen");
                # Media keys via Noctalia OSD
                "XF86AudioRaiseVolume" = locked (noctalia "volume-up");
                "XF86AudioLowerVolume" = locked (noctalia "volume-down");
                "XF86AudioMute" = (locked (noctalia "volume-mute")) // {
                  repeat = false;
                };
                "XF86AudioPlay" = (locked (noctalia "media toggle")) // {
                  repeat = false;
                };
                "XF86AudioNext" = locked (noctalia "media next");
                "XF86AudioPrev" = locked (noctalia "media previous");
                "XF86MonBrightnessUp" = locked (noctalia "brightness-up");
                "XF86MonBrightnessDown" = locked (noctalia "brightness-down");
                "Mod+Q" = once "window-close";
                # Focus
                "Mod+H" = "window-focus-or-output-left";
                "Mod+J" = "window-focus-or-workspace-down";
                "Mod+K" = "window-focus-or-workspace-up";
                "Mod+L" = "window-focus-or-output-right";
                "Mod+Tab" = "window-focus-last";
                # Move
                "Mod+Shift+H" = "window-move-or-output-left";
                "Mod+Shift+J" = "window-move-or-workspace-down";
                "Mod+Shift+K" = "window-move-or-workspace-up";
                "Mod+Shift+L" = "window-move-or-output-right";
                # Swap
                "Mod+Ctrl+H" = "window-swap-left";
                "Mod+Ctrl+J" = "window-swap-down";
                "Mod+Ctrl+K" = "window-swap-up";
                "Mod+Ctrl+L" = "window-swap-right";
                # Resize
                "Mod+Alt+H" = "window-modify-primary-extent -0.05";
                "Mod+Alt+L" = "window-modify-primary-extent 0.05";
                "Mod+Alt+J" = "window-modify-secondary-extent 0.05";
                "Mod+Alt+K" = "window-modify-secondary-extent -0.05";
                "Mod+R" = "window-cycle-primary-extent";
                "Mod+Shift+R" = "window-cycle-primary-extent-back";
                # Window state
                "Mod+F" = once "window-toggle-fullscreen";
                "Mod+M" = once "window-toggle-maximize";
                "Mod+Ctrl+M" = once "window-toggle-maximize-to-edges";
                "Mod+Shift+F" = once "window-toggle-floating";
                "Mod+Alt+F" = once "window-focus-switch-floating";
                "Mod+Shift+P" = once "window-toggle-pinned";
                "Mod+C" = "column-center";
                # Columns / tabs
                "Mod+Comma" = "window-consume-or-expel-left";
                "Mod+Period" = "window-consume-or-expel-right";
                "Mod+Ctrl+Comma" = "window-consume-from-left";
                "Mod+Ctrl+Period" = "window-consume-from-right";
                "Mod+W" = once "column-toggle-tabbed";
                "Mod+BracketRight" = "column-focus-tab-next";
                "Mod+BracketLeft" = "column-focus-tab-previous";
                # Master layout
                "Mod+I" = "layout-master-count-increase";
                "Mod+D" = "layout-master-count-decrease";
                "Mod+Alt+Space" = once "spawn ${lib.getExe layoutToggle}";
                # Overview, pointer
                "Mod+O" = once "overview-toggle";
                "Mod+WheelUp" = "window-focus-left";
                "Mod+WheelDown" = "window-focus-right";
                # Scratchpad
                "Mod+Grave" = once "scratchpad-toggle scratch";
                "Mod+Shift+Grave" = once "window-move-to-scratchpad scratch";
                "Mod+Ctrl+Grave" = once "window-restore-from-scratchpad scratch";
                "Mod+Shift+C" = once "scratchpad-toggle chat";
                "Mod+P" = once "spawn 1password --toggle";
              };
          };
        };
      };
  };
}
