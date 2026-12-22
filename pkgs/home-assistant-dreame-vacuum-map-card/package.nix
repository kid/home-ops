# The Dreame vacuum map dashboard card for Home Assistant, from its release: the built file isn't in the repo.
{
  stdenvNoCC,
  fetchurl,
}:
let
  # renovate: datasource=github-releases depName=noambergauz/dreame-vacuum-map-card
  rev = "v1.6.2";
in
stdenvNoCC.mkDerivation {
  pname = "home-assistant-dreame-vacuum-map-card";
  version = rev;

  src = fetchurl {
    url = "https://github.com/noambergauz/dreame-vacuum-map-card/releases/download/${rev}/dreame-vacuum-map-card.js";
    hash = "sha256-CPTpLn24eOXAIV11uFyRaJs3wrE50RMNkwxdsg7ko24=";
  };

  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    install -Dm444 $src $out/dreame-vacuum-map-card.js
    runHook postInstall
  '';
}
