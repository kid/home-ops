# Shell tools every interactive user gets: search, pagers, direnv, prompt.
{ den, ... }:
{
  den.aspects.home.shell = {
    includes = [ den.aspects.home.shell.fzf ];

    homeManager =
      { pkgs, ... }:
      {
        home.packages = with pkgs; [
          fd
          ripgrep
          jq
          yq
        ];

        programs = {
          bat.enable = true;

          htop.enable = true;

          direnv = {
            enable = true;
            nix-direnv.enable = true;
          };

          eza.enable = true;

          starship.enable = true;

          zoxide.enable = true;
        };
      };
  };
}
