# nix run .#provision-host-key <host>: generates and sops-encrypts the host's SSH key and post-quantum age key.
# The SSH key can't be the sops-nix identity: it would derive a classical X25519 key.
# A committed .pub without its .sops is a host that made its own SSH key, left alone.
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
