# nixpkgs' Atuin at the sync server's release (pin.nix), which can be ahead of nixpkgs.
{
  atuin,
  fetchFromGitHub,
  lib,
}:
let
  pin = import ./pin.nix;
in
atuin.overrideAttrs (
  finalAttrs: _: {
    version = pin.tag |> lib.splitString "@" |> lib.head;
    src = fetchFromGitHub {
      owner = "atuinsh";
      repo = "atuin";
      tag = "v${finalAttrs.version}";
      hash = pin.srcHash;
    };
    inherit (pin) cargoHash;
    # nixpkgs' list, less `clipboard`, which 18.30 dropped. buildRustPackage
    # renders the feature list into these when it's called, not from finalAttrs.
    cargoBuildFeatures = "ai,client,daemon,pty-proxy,sync";
    cargoCheckFeatures = finalAttrs.cargoBuildFeatures;
  }
)
