# Steam, gamemode, wine and nix-gaming's low-latency and platform tweaks.
{ inputs, den, ... }:
{
  flake-file.inputs = {
    nix-gaming.url = "github:fufexan/nix-gaming";
    nix-gaming.inputs.nixpkgs.follows = "nixpkgs";

    nix-gaming-edge.url = "github:powerofthe69/nix-gaming-edge";
    nix-gaming-edge.inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.desktop.gaming = {
    nixos =
      {
        host,
        lib,
        pkgs,
        ...
      }:
      {
        imports = with inputs.nix-gaming.nixosModules; [
          wine
          pipewireLowLatency
          platformOptimizations
        ];

        nix.settings = {
          extra-substituters = [ "https://nix-cache.tokidoki.dev/tokidoki" ];
          extra-trusted-public-keys = [ "tokidoki:MD4VWt3kK8Fmz3jkiGoNRJIW31/QAm7l1Dcgz2Xa4hk=" ];
        };

        nixpkgs.overlays = [ inputs.nix-gaming-edge.overlays.default ];

        programs = {
          steam = {
            enable = true;

            extraCompatPackages = with pkgs; [
              proton-ge-bin
              proton-cachyos
            ];

            package = pkgs.steam.override {
              extraPkgs =
                pkgs': with pkgs'; [
                  mangohud
                  gamemode
                  libxcursor
                  libxi
                  libxinerama
                  libxscrnsaver
                  libpng
                  libpulseaudio
                  libvorbis
                  stdenv.cc.cc.lib
                  libkrb5
                  keyutils
                ];
            };

            platformOptimizations.enable = true;
          };

          gamemode = {
            enable = true;
            enableRenice = true;
            settings = {
              general = {
                softrealtime = "auto";
                renice = 10;
                # amd-pstate-epp keeps EPP at `performance` after the governor goes back to
                # `powersave`, so boost through power-profiles-daemon instead of the governor.
                desiredgov = "powersave";
              };
              custom = {
                start = lib.getExe (
                  pkgs.writeShellApplication {
                    name = "gamemode-start";
                    runtimeInputs = [
                      pkgs.libnotify
                      pkgs.power-profiles-daemon
                    ];
                    text = ''
                      powerprofilesctl get > "$XDG_RUNTIME_DIR/gamemode-power-profile"
                      powerprofilesctl set performance
                      notify-send -a Gamemode 'Optimizations activated'
                    '';
                  }
                );
                end = lib.getExe (
                  pkgs.writeShellApplication {
                    name = "gamemode-end";
                    runtimeInputs = [
                      pkgs.coreutils
                      pkgs.libnotify
                      pkgs.power-profiles-daemon
                    ];
                    text = ''
                      powerprofilesctl set "$(cat "$XDG_RUNTIME_DIR/gamemode-power-profile" 2>/dev/null || echo balanced)"
                      rm -f "$XDG_RUNTIME_DIR/gamemode-power-profile"
                      notify-send -a Gamemode 'Optimizations deactivated'
                    '';
                  }
                );
              };
            };
          };

          wine = {
            enable = true;
            ntsync = true;
          };
        };

        services.pipewire.lowLatency.enable = true;

        # sched_ext's latency-oriented scheduler, on a fully preemptible kernel.
        services.scx-loader = {
          enable = true;
          config.default_sched = "scx_lavd";
        };
        boot.kernelParams = [ "preempt=full" ];

        environment.sessionVariables = {
          MESA_VK_WSI_PRESENT_MODE = "immediate";
          PROTON_USE_NTSYNC = 1;
        };

        programs.gamescope.args = lib.mkIf (host.hasAspect den.aspects.desktop.wayland) (
          lib.mkAfter [ "--expose-wayland" ]
        );
      };

    # hasAspect, not policy.when: at the user scope den's guard gets no host.
    homeManager =
      { host, lib, ... }:
      {
        home.sessionVariables = lib.mkIf (host.hasAspect den.aspects.desktop.wayland) {
          PROTON_ENABLE_WAYLAND = "1";
          PROTON_ENABLE_HDR = "1";
        };
      };
  };
}
