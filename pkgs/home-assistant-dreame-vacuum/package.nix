# Tasshack's Dreame vacuum integration for Home Assistant, from its release zip: the zip's sources differ from the tag's (obfuscated).
{
  stdenvNoCC,
  fetchurl,
  unzip,
}:
let
  # renovate: datasource=github-releases depName=Tasshack/dreame-vacuum
  rev = "v2.0.5";
in
stdenvNoCC.mkDerivation {
  pname = "home-assistant-dreame-vacuum";
  version = rev;

  src = fetchurl {
    url = "https://github.com/Tasshack/dreame-vacuum/releases/download/${rev}/dreame_vacuum.zip";
    hash = "sha256-1pKMyx/tTIor/ws5pcFaKbpVy9hX9tMZWgiY8TgSAMg=";
  };

  nativeBuildInputs = [ unzip ];
  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    unzip -q $src -d $out
    runHook postInstall
  '';
}
