# home-ops

My homelab, generated from one Nix flake. Every `.nix` file under `modules/` is a [den](https://den.denful.dev) aspect (a flake-parts module), and those aspects describe:

- the NixOS hosts, deployed with [colmena](https://github.com/zhaofengli/colmena)
- the k3s cluster `prd`, rendered to plain YAML by [nixidy](https://github.com/arnarg/nixidy) and applied by [Flux](https://fluxcd.io)
- the RouterOS devices and cloud resources (Cloudflare, 1Password, GitHub), applied with [OpenTofu](https://opentofu.org) through [tofunix](https://tofunix.projects.tf)
- secrets: [SOPS](https://github.com/getsops/sops) for bootstrap secrets, 1Password for everything else

Merging to `main` is a production deploy: Flux syncs the cluster from `main`. It also publishes the docs site, <https://kid.github.io/home-ops/>, where the diagrams below can be zoomed.

## How it fits together

```mermaid
flowchart LR
  M[modules/**/*.nix<br/>den aspects] --> N[nixosConfigurations] --> C[colmena apply] --> H[hosts]
  M --> X[nixidy env prd] --> W[nix run .#write-flake] --> MP[generated/manifests/prd/] --> F[Flux on main] --> K[k3s]
  M --> W
  W --> TJ[generated/stacks/**/main.tf.json] --> JT[just tofu stack plan/apply] --> CR[RouterOS / Cloudflare / 1Password / GitHub]
  W --> SY[.sops.yaml]
  W --> FN[flake.nix]
  W --> DG[generated/diagrams/]
```

den nests its scopes as flake → fleet → {network, routerosDevice, cluster, host, tofuStack}. An aspect's content keys decide what it produces: `nixos` for a host, `k8s-manifests` for the cluster, `tofu` for the tofu stack of the cluster, RouterOS device or named stack it belongs to. Cross-aspect channels (den quirks) carry values between scopes, e.g. firewall rules from networks and clusters onto the RouterOS devices, and k3s nodes from hosts onto their cluster.

## Diagrams

[`generated/diagrams/`](generated/diagrams/README.md) holds views of the fleet rendered by [den-diagram](https://github.com/denful/den-diagram) from the same pipeline run that builds the configuration, so they can't drift from it:

- the [scope topology](generated/diagrams/fleet/scope-topology.md), [policy resolution](generated/diagrams/fleet/policy-resolution.md) and [pipe flow](generated/diagrams/fleet/pipe-flow.md) (which scopes feed which through quirks)
- per host: every aspect that reaches it, and where its `nixos` content came from, e.g. [`k3s-prd-0`](generated/diagrams/hosts/k3s-prd-0.md)
- per cluster, RouterOS device and named stack: where its `k8s-manifests` or `tofu` content came from, e.g. [`prd`](generated/diagrams/clusters/prd.md), [`rb5009`](generated/diagrams/routeros/rb5009.md)

They are written by `nix run .#write-flake` (`modules/flake/diagrams.nix`), and `checks.diagrams` fails when they are stale. The [docs site](https://kid.github.io/home-ops/) shows the same views as gruvbox SVGs laid out by ELK, with pan and zoom; build it locally with `nix build .#docs`.

## Layout

|Path|Contents|
|---|---|
|`modules/flake/`|Flake outputs: devshell, formatter, checks, colmena, images, write hooks, `provision-*` apps|
|`modules/den/`|den schema, policies, quirks, and the kubernetes (nixidy) and tofu batteries|
|`modules/inventory/`|Plain data: fleet, networks (VLANs), devices (MAC/IP), access groups|
|`modules/fleet/`|One file per host, cluster, RouterOS device, named stack and user|
|`modules/aspects/`|Reusable aspects: system, services, home, desktop, kubernetes apps, RouterOS|
|`charts/`|Helm chart pins (see [`charts/README.md`](charts/README.md))|
|`generated/`|Committed output of `write-flake`: manifests, tofu stacks, diagrams. Never edit by hand|
|`secrets/`|SOPS-encrypted host keys and cluster bootstrap secrets|
|`tests/integration/`|NixOS VM tests for k3s and impermanence|
|`esphome/`|ESPHome device configs|

## Usage

`direnv allow` once; the devshell provides kubectl, flux, colmena, opentofu, sops and the rest.

```sh
nix flake check                    # everything CI gates on
nix fmt                            # treefmt
nix run .#write-flake              # regenerate flake.nix, generated/**, .sops.yaml

colmena apply --on <host>          # deploy a host
just tofu clusters-prd plan        # plan a tofu stack (also routeros-rb5009, routeros-crs320, cloudflare)
```

Changes go through a PR; CI runs `nix flake check` on the in-cluster runner. [`AGENTS.md`](AGENTS.md) has the full conventions.
