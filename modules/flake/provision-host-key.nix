# nix run .#provision-host-key <host> — generates the host's two keys
# locally, encrypts each private half with sops (binary mode — the payload is
# raw bytes, not YAML/JSON structured data), and commits the ciphertexts and
# the public halves to secrets/hosts/<host>/:
#   - ssh_host_ed25519_key: its SSH host key;
#   - age-key: its post-quantum age identity (`age-keygen -pq`), the one
#     sops-nix decrypts the host's secrets with (sops.age.keyFile). The SSH
#     key can't do that: sops-nix would derive a classical X25519 key from it.
# Uses this repo's existing sops recipients (.sops.yaml) — encryption only
# needs their public halves, so this needs no key material of its own.
#
# Each key is generated only if missing; a committed .pub without its .sops
# is a host that made its own SSH key (fw13), left alone.
#
# modules/flake/nixos-anywhere.nix consumes the committed keys at install
# time, injecting them via nixos-anywhere --extra-files so the host has its
# real, final identity from first boot — no first-boot keygen, no post-boot
# ssh-keyscan capture step.
{
  perSystem =
    { pkgs, ... }:
    {
      packages.provision-host-key = pkgs.writeShellApplication {
        name = "provision-host-key";
        runtimeInputs = [
          pkgs.age
          pkgs.openssh
          pkgs.sops
        ];
        text = ''
          host=''${1:?usage: provision-host-key <host>}
          host_dir="secrets/hosts/$host"
          ssh_sops="$host_dir/ssh_host_ed25519_key.sops"
          ssh_pub="$host_dir/ssh_host_ed25519_key.pub"
          age_sops="$host_dir/age-key.sops"
          age_pub="$host_dir/age-key.pub"

          mkdir -p "$host_dir"
          tmp="$(mktemp -d)"
          trap 'rm -rf "$tmp"' EXIT

          if [[ -f "$ssh_pub" ]]; then
            echo "==> $host already has an SSH host key ($ssh_pub), skipping."
          else
            echo "==> Generating ed25519 host key for $host..."
            ssh-keygen -t ed25519 -N "" -f "$tmp/ssh" -C "root@$host" >/dev/null
            sops --input-type binary --output-type binary --encrypt --filename-override "$ssh_sops" --output "$ssh_sops" "$tmp/ssh"
            cp "$tmp/ssh.pub" "$ssh_pub"
            echo "==> Committed: $ssh_sops, $ssh_pub"
          fi

          if [[ -f "$age_sops" ]]; then
            echo "==> $host already has an age key ($age_sops), skipping."
          else
            echo "==> Generating post-quantum age key for $host..."
            age-keygen -pq -o "$tmp/age" 2>/dev/null
            sops --input-type binary --output-type binary --encrypt --filename-override "$age_sops" --output "$age_sops" "$tmp/age"
            age-keygen -y "$tmp/age" > "$age_pub"
            echo "==> Committed: $age_sops, $age_pub"
          fi

          echo "==> Run 'nix run .#write-flake' to add $host as an sops recipient."
        '';
      };
    };
}
