# Refreshes a pin's hash after Renovate bumps its version: refresh-nix-hash <file> <dep-name> <new-value>
{
  writeShellApplication,
  gawk,
  gnused,
  jq,
  nix-update,
  path,
}:
writeShellApplication {
  name = "refresh-nix-hash";
  runtimeInputs = [
    gawk
    gnused
    jq
    nix-update
  ];
  text = ''
    if [ "$#" -ne 3 ]; then
      echo "usage: refresh-nix-hash <file> <dep-name> <new-value>" >&2
      exit 1
    fi
    file=$1
    dep_name=$2
    rev=$3

    case "$file" in
      pkgs/by-name/*/package.nix)
        attr=''${file#pkgs/by-name/}
        attr=''${attr%/package.nix}
        # nix-update's updateScript runner imports <nixpkgs>, even for flakes.
        NIX_PATH="nixpkgs=${path}''${NIX_PATH:+:$NIX_PATH}" \
          nix-update --flake --use-update-script --version=skip --override-filename "$file" "$attr"
        exit 0
        ;;
      pkgs/*/package.nix)
        src="(import ${path} { }).callPackage $PWD/$file { }"
        url=$(nix eval --impure --raw --expr "($src).src.url")
        old_hash=$(nix eval --impure --raw --expr "($src).src.outputHash")
        if ! grep -qF "$old_hash" "$file"; then
          echo "$file: src hash $old_hash is not written literally in the file" >&2
          exit 1
        fi
        new_hash=$(nix store prefetch-file --json --hash-type sha256 "$url" | jq -r .hash)
        sed -i "s|$old_hash|$new_hash|" "$file"
        echo "$file: $url -> $new_hash"
        exit 0
        ;;
    esac

    owner=''${dep_name%%/*}
    repo=''${dep_name#*/}

    # The fetchFromGitHub call holding the pin, its braces balanced from its opening line.
    call=$(awk -v anchor="rev = \"$rev\";" '
      !open && /fetchFromGitHub[[:space:]]*\{/ { open = 1; depth = 0; buf = ""; found = 0 }
      open {
        buf = buf $0 "\n"
        depth += gsub(/\{/, "{") - gsub(/\}/, "}")
        if (index($0, anchor)) found = 1
        if (depth == 0) {
          if (found) { printf "%s", buf; exit }
          open = 0
        }
      }
    ' "$file")

    if grep -q 'sparseCheckout' <<< "$call"; then
      # Its hash covers only the checked-out paths: fetch the call as written.
      call=$(sed -E '1s/^.*fetchFromGitHub[[:space:]]*\{/pkgs.fetchFromGitHub {/; s/hash = "[^"]*";/hash = pkgs.lib.fakeHash;/; $s/\};[[:space:]]*$/}/' <<< "$call")
      expr="let pkgs = import ${path} { }; in $call"
    else
      expr="let pkgs = import ${path} { }; in pkgs.fetchFromGitHub { owner = \"$owner\"; repo = \"$repo\"; rev = \"$rev\"; hash = pkgs.lib.fakeHash; }"
    fi

    if output=$(nix-build --no-out-link -E "$expr" 2>&1); then
      echo "fetchFromGitHub succeeded with a fake hash for $dep_name@$rev — unexpected" >&2
      exit 1
    fi

    new_hash=$(grep -oP 'got:\s+\K\S+' <<< "$output" || true)
    if [ -z "$new_hash" ]; then
      echo "could not determine the correct hash for $dep_name@$rev:" >&2
      echo "$output" >&2
      exit 1
    fi

    if ! grep -q "rev = \"$rev\";" "$file"; then
      echo "$file: no literal 'rev = \"$rev\";' to anchor the hash on" >&2
      exit 1
    fi
    sed -i "/rev = \"$rev\";/,/hash = \"/{s|hash = \"[^\"]*\";|hash = \"$new_hash\";|}" "$file"
    echo "$file: $dep_name@$rev -> $new_hash"
  '';
}
