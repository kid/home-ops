# The Roborock custom map integration for Home Assistant, from its release zip: the zip's manifest carries the version, the tag's doesn't.
{
  stdenvNoCC,
  fetchurl,
  unzip,
}:
let
  # renovate: datasource=github-releases depName=Python-roborock/RoborockCustomMap
  rev = "0.1.6";
in
stdenvNoCC.mkDerivation {
  pname = "home-assistant-roborock-custom-map";
  version = rev;

  src = fetchurl {
    url = "https://github.com/Python-roborock/RoborockCustomMap/releases/download/${rev}/roborock_custom_map.zip";
    hash = "sha256-cJ+PHq7BKPlGXZizd0+qxM7k0LIRf3+o83O+Y54Z2A8=";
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
