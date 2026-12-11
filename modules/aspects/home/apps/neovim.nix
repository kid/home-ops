# kid's Neovim build (kid/neovim) as the default editor.
{ inputs, ... }:
{
  # Pinned by rev so Renovate bumps it in its own PR.
  flake-file.inputs.neovim-flake.url = "github:kid/neovim/3811406fd6cad0967266b594285ef034d7da6ed4";

  den.aspects.home.apps.neovim = {
    os.nixpkgs.overlays = [ inputs.neovim-flake.overlays.default ];

    homeManager =
      { pkgs, ... }:
      {
        home = {
          packages = with pkgs; [ my-neovim ];
          sessionVariables.EDITOR = "nvim";
          shellAliases.vimdiff = "nvim -d";
        };
      };
  };
}
