# macOS system defaults (Dock, Finder, TouchID sudo), and nix-darwin itself.
_: {
  # den instantiates darwin hosts with inputs.darwin.lib.darwinSystem.
  flake-file.inputs.darwin = {
    url = "github:lnl7/nix-darwin/master";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  den.aspects.system.macos.system.darwin = {
    security.pam.services.sudo_local.touchIdAuth = true;
    system = {
      defaults = {
        dock = {
          autohide = true;
          wvous-tl-corner = 2; # Mission Control
          wvous-bl-corner = 3; # Application Windows
          wvous-br-corner = 4; # Desktop
        };

        finder = {
          _FXShowPosixPathInTitle = true;
          AppleShowAllExtensions = true;
          FXEnableExtensionChangeWarning = false;
          QuitMenuItem = true;
          ShowPathbar = true;
          ShowStatusBar = true;
        };
      };

      keyboard = { };
    };
  };
}
