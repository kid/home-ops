# Noctalia greeter as the display manager, themed from stylix.
_: {
  den.aspects.desktop.noctalia-greeter = {
    persist.directories = [
      {
        directory = "/var/lib/noctalia-greeter";
        user = "greeter";
        group = "greeter";
        mode = "0750";
      }
    ];

    nixos =
      { config, ... }:
      {
        services.displayManager = {
          noctalia-greeter = {
            enable = true;
            settings = {
              # Otherwise the first discovered session (Plasma) wins.
              session.default = config.services.displayManager.defaultSession;
              appearance = with config.lib.stylix.colors.withHashtag; {
                scheme = "Synced";
                theme_mode = if config.stylix.polarity == "dark" then "dark" else "light";
                font_family = config.stylix.fonts.sansSerif.name;
                palette = {
                  primary = base0D;
                  on_primary = base00;
                  secondary = base0E;
                  on_secondary = base00;
                  tertiary = base0C;
                  on_tertiary = base00;
                  error = base08;
                  on_error = base00;
                  surface = base00;
                  on_surface = base05;
                  surface_variant = base01;
                  on_surface_variant = base04;
                  outline = base03;
                  shadow = base00;
                  hover = base0C;
                  on_hover = base00;
                };
                wallpaper = {
                  path = "${config.stylix.image}";
                  fill_mode = "crop";
                };
              };
            };
          };
        };

        # A fingerprint login leaves pam_kwallet without a password, so kdewallet stays locked.
        security.pam.services.login.fprintAuth = false;
      };
  };
}
