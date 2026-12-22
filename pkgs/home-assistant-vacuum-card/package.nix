# The vacuum dashboard card for Home Assistant, from its release: the built file isn't in the repo.
{
  stdenvNoCC,
  fetchurl,
}:
let
  # renovate: datasource=github-releases depName=denysdovhan/vacuum-card
  rev = "v2.12.0";
in
stdenvNoCC.mkDerivation {
  pname = "home-assistant-vacuum-card";
  version = rev;

  src = fetchurl {
    url = "https://github.com/denysdovhan/vacuum-card/releases/download/${rev}/vacuum-card.js";
    hash = "sha256-oTF0kLkKvaSGORnCWl7ASWMDBgj3Odzhd7NskJZgYuo=";
  };

  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    install -Dm444 $src $out/vacuum-card.js
    runHook postInstall
  '';
}
