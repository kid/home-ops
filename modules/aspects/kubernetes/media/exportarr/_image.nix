# The exportarr sidecars' image (./default.nix): nixpkgs' exportarr, built
# from the pinned v3 source (./_source.nix).
{
  callPackage,
  dockerTools,
  exportarr,
}:
let
  src = callPackage ./_source.nix { };
  version = "3.0.0-unstable-2026-06-11";
  package = exportarr.overrideAttrs (old: {
    inherit src version;
    vendorHash = "sha256-SpihTpwq83Z7QRz+d5UNz/HnYGtVnVP4Ub8zI0LNei4=";
    ldflags = old.ldflags ++ [
      "-X main.version=${version}"
      "-X main.revision=${src.rev}"
    ];
  });
in
dockerTools.streamLayeredImage {
  name = "home-ops-exportarr";
  contents = [ package ];
  config = {
    Entrypoint = [ "/bin/exportarr" ];
    # Upstream's image's user; the pods set their own.
    User = "65532:65532";
  };
}
