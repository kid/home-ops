# kid's Neovim build (kid/neovim) as the default editor.
{ inputs, ... }:
{
  # Pinned by rev so Renovate bumps it in its own PR (.renovaterc.json5); kid/neovim's CI requests that run on every push to main.
  flake-file.inputs.neovim-flake.url = "github:kid/neovim/7db21e28dc744f3b88501308e00dfada18600fae";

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
