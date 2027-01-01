# Rehashes every pin bumped in the working tree, before write-flake:
# Renovate applies a grouped branch's bumps at once, so per-pin rehashes would leave later hashes stale.
_: {
  perSystem =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      packages.rehash-changed-pins = pkgs.writeShellApplication {
        name = "rehash-changed-pins";
        runtimeInputs = [
          pkgs.git
          pkgs.gawk
          pkgs.gnugrep
          pkgs.gnused
          config.packages.rehash-chart
          config.packages.refresh-nix-hash
          config.packages.rehash-tofu-provider
        ];
        text = ''
          git diff --name-only HEAD -- '*.nix' | while IFS= read -r file; do
            case "$file" in
              charts/*/*/default.nix)
                rehash-chart "$file"
                continue
                ;;
              pkgs/atuin/pin.nix)
                # The source first: the vendored crates are fetched from it.
                for pair in srcHash:src cargoHash:cargoDeps; do
                  key=''${pair%%:*}
                  sed -i "s|$key = \"[^\"]*\";|$key = \"${lib.fakeHash}\";|" "$file"
                  output=$(nix build --no-link --impure --extra-experimental-features pipe-operators --expr \
                    "((import ${pkgs.path} { }).callPackage $PWD/pkgs/atuin/package.nix { }).''${pair#*:}" 2>&1 || true)
                  hash=$(grep -oP 'got:\s+\K\S+' <<< "$output" || true)
                  if [ -z "$hash" ]; then
                    echo "$file: could not determine $key:" >&2
                    echo "$output" >&2
                    exit 1
                  fi
                  sed -i "s|$key = \"[^\"]*\";|$key = \"$hash\";|" "$file"
                  echo "$file: $key -> $hash"
                done
                continue
                ;;
            esac
            # `# renovate: datasource=github-releases depName=<owner/repo>`,
            # then the pin's `rev = "<tag>";` line.
            awk '
              /^[[:space:]]*# renovate: datasource=github-releases depName=/ {
                match($0, /depName=[^ ]+/)
                dep = substr($0, RSTART + 8, RLENGTH - 8)
                getline
                if (match($0, /rev = "[^"]+"/)) print dep, substr($0, RSTART + 7, RLENGTH - 8)
              }
            ' "$file" | while read -r dep rev; do
              refresh-nix-hash "$file" "$dep" "$rev"
            done
            # `# renovate: datasource=terraform-provider depName=<owner/repo>`,
            # then the pin's `version = "<version>";` line.
            awk '
              /^[[:space:]]*# renovate: datasource=terraform-provider depName=/ {
                match($0, /depName=[^ ]+/)
                dep = substr($0, RSTART + 8, RLENGTH - 8)
                getline
                if (match($0, /version = "[^"]+"/)) print dep, substr($0, RSTART + 11, RLENGTH - 12)
              }
            ' "$file" | while read -r dep version; do
              rehash-tofu-provider "$file" "$dep" "$version"
            done
          done
        '';
      };
    };
}
