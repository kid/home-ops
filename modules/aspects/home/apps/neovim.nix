# kid's Neovim build (kid/neovim) as the default editor.
{ inputs, ... }:
{
  # Pinned by rev so Renovate bumps it in its own PR (.renovaterc.json5); kid/neovim's CI requests that run on every push to main.
  flake-file.inputs.neovim-flake.url = "github:kid/neovim/88a184786b28ffe8b9aa8f8f2813afd069800b25";

  den.aspects.apps.neovim = {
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
