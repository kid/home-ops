# Shell tools every interactive user gets: search, pagers, direnv, prompt.
{ den, ... }:
{
  den.aspects.shell = {
    includes = [ den.aspects.shell.fzf ];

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
