# Rehashes a chart pin: Renovate bumps only its `version`, never its `chartHash`.
_: {
  perSystem =
    {
      pkgs,
      inputs',
      ...
    }:
    {
      packages.rehash-chart = pkgs.writeShellApplication {
        name = "rehash-chart";
        runtimeInputs = [ inputs'.nixhelm.packages.helmupdater ];
        text = ''
          if [ "$#" -ne 1 ]; then
            echo "usage: rehash-chart charts/<org>/<chart>/default.nix" >&2
            exit 1
          fi
          file=$1

          case "$file" in
            charts/*/*/default.nix) ;;
            *)
              echo "rehash-chart: not a charts/<org>/<chart>/default.nix pin: $file" >&2
              exit 1
              ;;
          esac

          pin=''${file#charts/}
          pin=''${pin%/default.nix}
          helmupdater rehash "$pin"
          echo "$file: rehashed $pin"
        '';
      };
    };
}
