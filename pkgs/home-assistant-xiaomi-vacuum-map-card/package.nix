# The Xiaomi vacuum map dashboard card for Home Assistant, from its release: the built file isn't in the repo.
{
  stdenvNoCC,
  fetchurl,
}:
let
  # renovate: datasource=github-releases depName=PiotrMachowski/lovelace-xiaomi-vacuum-map-card
  rev = "v2.4.1";
in
stdenvNoCC.mkDerivation {
  pname = "home-assistant-xiaomi-vacuum-map-card";
  version = rev;

  src = fetchurl {
    url = "https://github.com/PiotrMachowski/lovelace-xiaomi-vacuum-map-card/releases/download/${rev}/xiaomi-vacuum-map-card.js";
    hash = "sha256-brVExnBIBgfHXYIyG7XRkyx4EJjB80ORCE7O/Kwj1EU=";
  };

  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    install -Dm444 $src $out/xiaomi-vacuum-map-card.js
    runHook postInstall
  '';
}
