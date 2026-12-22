# Home Assistant's custom integrations and dashboard cards, by their path under /config.
# Renovate bumps the pins; ./_image.nix bakes them into the image home-assistant.nix mounts.
{ callPackage, fetchFromGitHub }:
let
  pkg = name: callPackage ../../../../pkgs/home-assistant-${name}/package.nix { };
  # No release asset: HACS installs it from the tag's source.
  frigate = fetchFromGitHub {
    owner = "blakeblackshear";
    repo = "frigate-hass-integration";
    # renovate: datasource=github-releases depName=blakeblackshear/frigate-hass-integration
    rev = "v5.16.0";
    hash = "sha256-+f56j55dqrhEx5vjaGx78cXhFo7GPZ/HAXsDCt29+H4=";
  };
in
{
  "custom_components/dreame_vacuum" = pkg "dreame-vacuum";
  "custom_components/frigate" = "${frigate}/custom_components/frigate";
  "custom_components/roborock_custom_map" = pkg "roborock-custom-map";
  "www/community/dreame-vacuum-map-card" = pkg "dreame-vacuum-map-card";
  "www/community/lovelace-xiaomi-vacuum-map-card" = pkg "xiaomi-vacuum-map-card";
  "www/community/vacuum-card" = pkg "vacuum-card";
}
