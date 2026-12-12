# kid's Neovim build (kid/neovim) as the default editor.
{ inputs, ... }:
{
  # Pinned by rev so Renovate bumps it in its own PR.
  flake-file.inputs.neovim-flake.url = "github:kid/neovim/c62b444f5944569d58506d93c4bc354440caf07d";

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
