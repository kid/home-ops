# nix run .#nixos-anywhere-install <host> <ip> [--dry-run]: remote NixOS install with the host's committed keys.
# Keys land under persist/: impermanence bind-mounts them into place.
{
  inputs,
  ...
}:
{
  flake-file.inputs.nixos-anywhere.url = "github:nix-community/nixos-anywhere";

  perSystem =
    {
      system,
      pkgs,
      config,
      ...
    }:
    {
      packages.nixos-anywhere-install = pkgs.writeShellApplication {
        name = "nixos-anywhere-install";
        # nixos-anywhere needs an ambient `setsid --wait`.
        runtimeInputs = [
          inputs.nixos-anywhere.packages.${system}.default
          pkgs.util-linux
          pkgs.sops
          config.packages.provision-host-key
        ];
        text = ''
          dry_run=false
          args=()
          for arg in "$@"; do
            if [[ "$arg" == "--dry-run" ]]; then
              dry_run=true
            else
              args+=("$arg")
            fi
          done
          set -- "''${args[@]+"''${args[@]}"}"

          host=''${1:?usage: nixos-anywhere-install <host> <ssh-target, e.g. root@10.0.40.40> [--dry-run]}
          target=''${2:?usage: nixos-anywhere-install <host> <ssh-target, e.g. root@10.0.40.40> [--dry-run]}

          host_dir="secrets/hosts/$host"

          if [[ ! -f "$host_dir/ssh_host_ed25519_key.sops" || ! -f "$host_dir/age-key.sops" ]]; then
            echo "==> Missing committed keys for $host, provisioning them..."
            provision-host-key "$host"
          fi

          tmp="$(mktemp -d)"
          trap 'rm -rf "$tmp"' EXIT

          echo "==> Decrypting SSH host key and age key for $host..."
          install -d -m755 "$tmp/persist/etc/ssh" "$tmp/persist/var/lib/sops-nix"
          sops --decrypt --input-type binary --output-type binary "$host_dir/ssh_host_ed25519_key.sops" > "$tmp/persist/etc/ssh/ssh_host_ed25519_key"
          chmod 600 "$tmp/persist/etc/ssh/ssh_host_ed25519_key"
          cp "$host_dir/ssh_host_ed25519_key.pub" "$tmp/persist/etc/ssh/ssh_host_ed25519_key.pub"
          chmod 644 "$tmp/persist/etc/ssh/ssh_host_ed25519_key.pub"
          sops --decrypt --input-type binary --output-type binary "$host_dir/age-key.sops" > "$tmp/persist/var/lib/sops-nix/key.txt"
          chmod 600 "$tmp/persist/var/lib/sops-nix/key.txt"

          nixos_anywhere_args=(--flake ".#$host" "$target" --extra-files "$tmp")

          if [[ "$dry_run" == true ]]; then
            echo "[DRY RUN] Would run: nixos-anywhere ''${nixos_anywhere_args[*]}"
            exit 0
          fi

          echo "==> Installing NixOS host '$host' onto $target via nixos-anywhere..."
          nixos-anywhere "''${nixos_anywhere_args[@]}"
        '';
      };
    };
}
