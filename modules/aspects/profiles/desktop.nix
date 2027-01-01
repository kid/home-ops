{ den, ... }:
{
  # Linux graphical desktop: everything vulkan and fw13 share. Host-included only.
  den.aspects.profiles.desktop.includes = with den.aspects; [
    profiles.workstation
    home.stylix
    desktop.xdg
    desktop.plasma
    desktop.umbriel
    desktop.xremap
    desktop.noctalia-greeter
    desktop.gaming
    desktop.personal
    home.apps.firefox
    home.apps.ghostty
    home.apps.neovim
    home.apps.wezterm
    home.ai
    home.rex
    games.kitten-space-agency
    dev.arduino
  ];
}
