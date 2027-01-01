# rex-pack: runs coding-agent workers in Rex panes beside the caller, for the software factory.
{
  buildNpmPackage,
  fetchFromGitHub,
  nodejs_26,
}:
let
  # Bumped by hand: a new version also needs npmDepsHash, which the Renovate
  # hash refresh for pkgs/*/package.nix doesn't update.
  rev = "v1.3.0";
in
buildNpmPackage {
  pname = "rex-pack";
  version = rev;

  src = fetchFromGitHub {
    owner = "boundsj";
    repo = "rex-pack";
    tag = rev;
    hash = "sha256-7RGQycmKHOKaZI7WPsAB7edeNGwe6gO4sKrhBQ/QPVE=";
  };

  nodejs = nodejs_26;
  npmDepsHash = "sha256-uPnqVNEor+gJf6D9ptExOdGUCI8OQ0EhXS112KRWlNY=";

  meta.mainProgram = "rex-pack";
}
