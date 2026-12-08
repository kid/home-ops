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

## Core tools

|Category|Tool|Purpose|
|---|---|---|
|Configuration|[Nix flakes](https://nixos.wiki/wiki/Flakes), [flake-parts](https://flake.parts), [den](https://den.denful.dev)|Every host, app, stack and secret recipient is a den aspect; `nix run .#write-flake` renders the committed outputs|
|Hosts|[NixOS](https://nixos.org), [colmena](https://github.com/zhaofengli/colmena), [nixos-anywhere](https://github.com/nix-community/nixos-anywhere), [disko](https://github.com/nix-community/disko)|Install over SSH, deploy from a workstation; ZFS root rolled back to empty on every boot ([impermanence](https://github.com/nix-community/impermanence))|
|Kubernetes|[k3s](https://k3s.io), [nixidy](https://github.com/arnarg/nixidy), [Helm](https://helm.sh)|Single-node cluster `prd` on `k3s-prd-0`; charts rendered to plain YAML at build time, pinned in `charts/`|
|GitOps|[Flux Operator](https://fluxcd.control-plane.io/operator/)|Reconciles `generated/manifests/prd/` from `main`|
|Infrastructure|[OpenTofu](https://opentofu.org), [tofunix](https://tofunix.projects.tf)|RouterOS (rb5009, crs320), Cloudflare, 1Password and GitHub resources, including this repository's settings, Pages and branch ruleset; state in Cloudflare R2|
|Bootstrap secrets|[SOPS](https://github.com/getsops/sops) + [age](https://github.com/FiloSottile/age), [sops-nix](https://github.com/Mic92/sops-nix)|Host SSH keys, the k3s token, the cluster CA and the 1Password service-account token|
|Runtime secrets|[1Password](https://1password.com), [External Secrets](https://external-secrets.io), [secretspec](https://secretspec.dev)|Apps read vault `home-ops-prd`; tofu's credentials come from 1Password through `just tofu`|
|Updates|[Renovate](https://docs.renovatebot.com) (in-cluster)|Bumps charts, images, flake inputs and providers, then rehashes pins and reruns `write-flake`|
|CI|GitHub Actions on an in-cluster runner|`nix flake check`, image pushes, a closure diff on every PR|

## Core Kubernetes components

```mermaid
flowchart LR
  internet([Internet]) --> cfd
  lan([LAN clients]) --> eg

  subgraph ingress["Ingress"]
    cfd["cloudflared<br/>Cloudflare Tunnel Gateway"]
    eg["Envoy Gateway<br/>Gateway apps at 10.0.42.2"]
  end

  subgraph network["Networking"]
    cilium["Cilium<br/>CNI, kube-proxy replacement, host firewall"]
    bgp["Cilium BGP + LB IPAM<br/>10.0.42.0/24 advertised to rb5009"]
    coredns["CoreDNS"]
  end

  subgraph dnstls["DNS and TLS"]
    certmanager["cert-manager<br/>Let's Encrypt DNS-01, cluster CA"]
    trustmanager["trust-manager"]
    extdns["external-dns<br/>RouterOS and Cloudflare"]
  end

  subgraph identity["Secrets and identity"]
    onepassword[("1Password<br/>vault home-ops-prd")]
    eso["External Secrets"]
    kanidm["Kanidm<br/>OIDC provider"]
  end

  subgraph storage["Storage and backup"]
    zfs["OpenEBS ZFS LocalPV<br/>zroot/k8s on k3s-prd-0"]
    snapshots["snapshot-controller"]
    kopiur["kopiur<br/>to Cloudflare R2 and on-site"]
  end

  subgraph observability["Observability"]
    otel["OpenTelemetry Collector"]
    victoria["VictoriaMetrics + VictoriaLogs"]
    grafana["Grafana Operator"]
  end

  subgraph ops["GitOps and automation"]
    flux["Flux Operator<br/>+ GitHub webhook receiver"]
    arc["Actions Runner Controller"]
    renovate["Renovate Operator"]
  end

  cfd --> apps([Apps])
  eg --> apps
  bgp -->|LoadBalancer IPs| eg
  certmanager -->|wildcard certificate| eg
  kanidm -->|OIDC SecurityPolicy| eg
  extdns -->|DNS records for routes| eg
  onepassword --> eso -->|Secrets| apps
  zfs -->|volumes| apps
  kopiur -->|backs up and restores| zfs
  snapshots --> kopiur
  otel -->|logs| victoria --> grafana
  flux -->|reconciles| apps
```

|Area|Components|Namespace|Role|
|---|---|---|---|
|Networking|Cilium, Cilium BGP and LB IPAM, CoreDNS|`kube-system`|Native-routing CNI without kube-proxy, host firewall and network policies, LoadBalancer IPs advertised over BGP to rb5009, cluster DNS at 172.42.0.10|
|Ingress|Envoy Gateway, cloudflared, Gateway API CRDs|`envoy-gateway-system`, `cloudflare-tunnel-system`|Gateway `apps` for the LAN, a Cloudflare Tunnel Gateway for public routes|
|DNS and TLS|external-dns (RouterOS, Cloudflare), cert-manager, trust-manager|`external-dns`, `cert-manager`|Records in rb5009's DNS and in Cloudflare; Let's Encrypt wildcard certificate over Cloudflare DNS-01; the cluster CA published to every namespace|
|Secrets and identity|External Secrets, Kanidm (kaniop)|`external-secrets`, `kanidm`|ClusterSecretStore `onepassword`; single sign-on for the apps' UIs through Envoy SecurityPolicies (`cluster.methods.mkOidcAuth`)|
|Storage and backup|OpenEBS ZFS LocalPV, snapshot-controller, kopiur|`zfs-localpv`, `snapshot-controller`, `kopiur-system`|Default StorageClass `zfs` on `zroot/k8s`; per-app snapshots to R2 and to an on-site repository, restored into a rebuilt cluster|
|Observability|VictoriaMetrics k8s stack, VictoriaLogs, OpenTelemetry Collector, Grafana Operator|`monitoring`|Metrics, logs, alerts and dashboards|
|GitOps and automation|Flux Operator, Flux MCP, Actions Runner Controller, Renovate Operator|`flux-system`, `arc-system`, `arc-runners`, `renovate`|Reconciles the cluster from `main`; runs this repo's CI; opens dependency PRs|
|Workloads|Home Assistant, Mosquitto, Zigbee2MQTT, Frigate; Plex, Sonarr, Radarr, Prowlarr, SABnzbd, Unpackerr, Recyclarr; Atuin|`home-assistant`, `media`, `atuin`|Home automation, media, shell history sync|

Each app is a den aspect under `modules/aspects/kubernetes/<app>/`, enabled in `modules/fleet/clusters/prd.nix`. nixidy gives each one a namespace (with Pod Security labels), a Flux Kustomization with its `dependsOn`, and its own CiliumNetworkPolicies.

## GitOps flow

```mermaid
flowchart TD
  dev([Change in modules/]) -->|nix run .#write-flake| pr["Pull request<br/>source + generated/"]
  renovate["Renovate<br/>in-cluster"] -->|bump, rehash pins, write-flake| pr
  pr --> ci["CI on the in-cluster runner<br/>nix flake check, push images<br/>to ghcr.io, closure diff"]
  ci -->|review, merge| main[("main")]
  main -->|push webhook through<br/>the Cloudflare Tunnel| receiver["Flux Receiver"]
  receiver --> source["source-controller<br/>generated/manifests/prd/apps"]
  main -.->|poll| source
  source --> kustomize["kustomize-controller<br/>one Kustomization per app,<br/>in dependsOn order"]
  kustomize --> k3s["k3s prd"]
  onepassword[("1Password")] --> eso["External Secrets"] --> k3s
  main -.->|by hand: colmena apply| hosts["NixOS hosts"]
  main -.->|by hand: just tofu stack apply| tofu["RouterOS, Cloudflare,<br/>1Password, GitHub"]
  main -->|docs.yaml| pages["Docs site"]
```

- Manifests are rendered at build time: nixidy evaluates every app's Helm chart and resources, and `write-flake` commits the YAML under `generated/manifests/prd/`. Flux never runs Helm; it applies plain YAML, and every change is reviewable as a diff in the PR.
- `nix flake check` fails when any generated file is stale, so a PR always carries the output of its source change. Custom images are built by Nix and referenced by their Nix hash (`ghcr.io/kid/home-ops-<name>:<hash>`); CI pushes the missing ones before merge.
- Flux reconciles on GitHub's push webhook, which reaches a Receiver through the Cloudflare Tunnel; tofu creates the GitHub webhook itself. Apps' Kustomizations also resync every 10 minutes.
- Hosts and tofu stacks are deployed by hand after merge: `colmena apply --on <host>`, `just tofu <stack> apply`.

## Bootstrap

From a workstation, once per cluster and host:

```sh
nix run .#provision-k3s-token prd               # secrets/clusters/prd/k3s-token.sops
nix run .#provision-cluster-ca prd              # secrets/clusters/prd/cluster-ca.sops
nix run .#provision-host-key k3s-prd-0          # the host's SSH key, its age recipient
nix run .#write-flake                           # add the host to .sops.yaml
nix run .#nixos-anywhere-install k3s-prd-0 root@<ip>
```

The 1Password service-account token has no provision app: encrypt it with `sops` as `secrets/clusters/prd/onepassword-service-account-token.sops`. On first boot, systemd units in `modules/aspects/services/k3s/bootstrap.nix` bring the cluster up to the point where Flux can take over, applying the manifests baked into the host's system from `generated/manifests/prd/`:

```mermaid
flowchart LR
  k3s["k3s"] --> ns["Namespaces"] --> crds["CRDs"] --> cilium["Cilium, then its<br/>LB pool and BGP"] --> coredns["CoreDNS"]
  ca["Seed cluster-ca<br/>from SOPS"] --> cm
  token["Seed 1Password token<br/>from SOPS"] -.->|read by External Secrets| gitops
  coredns --> cm["cert-manager<br/>+ ClusterIssuers"] --> flux["Flux Operator<br/>+ FluxInstance"] -->|takes over| gitops(["GitOps flow"])
```

Each wave skips itself when its resources already exist, and the namespace and CRD waves stop running once Flux does, so a reboot never fights Flux. RouterOS and Cloudflare come from their tofu stacks: `just tofu routeros-rb5009 apply` before `routeros-crs320`, which is reached through rb5009's management network. A RouterOS device reset to an empty configuration comes back through its bootstrap script, described in `modules/aspects/routeros/README.md` (on the docs site: RouterOS bootstrap). `just tofu github apply` sets up this repository: its settings, the `main` ruleset and GitHub Pages for the docs site.

## Network

rb5009 routes eight VLANs and is the only path to the internet; crs320 is the switch. The cluster's node sits on the K3s VLAN; Cilium peers with rb5009 over BGP and advertises the LoadBalancer pool 10.0.42.0/24, where the API server (10.0.42.1) and the `apps` Gateway (10.0.42.2) have fixed addresses. Public apps are reached through a Cloudflare Tunnel instead.

The [network page](generated/diagrams/fleet/network.md) is generated from the inventory: a diagram of every VLAN with its devices' addresses, plus tables of the VLANs, the cluster's networks and both RouterOS devices' switch ports.

## Diagrams

[`generated/diagrams/`](generated/diagrams/README.md) holds views of the fleet rendered from the same evaluation that builds the configuration (den's capture through [den-diagram](https://github.com/denful/den-diagram), and the inventory), so they can't drift from it:

- the [scope topology](generated/diagrams/fleet/scope-topology.md), [policy resolution](generated/diagrams/fleet/policy-resolution.md) and [pipe flow](generated/diagrams/fleet/pipe-flow.md) (which aspects feed which scopes through quirks)
- the [network](generated/diagrams/fleet/network.md): VLANs, devices, the cluster's BGP and LoadBalancer pool, switch ports
- the [Flux apps](generated/diagrams/fleet/flux.md): every app's Kustomization and its `dependsOn`
- a [fleet summary](generated/diagrams/fleet/summary.md): aspects per host, pipes and the policies that fired, as tables

They are written by `nix run .#write-flake` (`modules/flake/diagrams.nix`), and `checks.diagrams` fails when they are stale. The [docs site](https://kid.github.io/home-ops/) shows the same views as gruvbox SVGs with pan and zoom; preview it locally with `nix run .#docs-serve` (then <http://localhost:8000>).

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
colmena apply-local --sudo         # deploy the host you're on (fw13, vulkan)
just tofu clusters-prd plan        # plan a tofu stack (also routeros-rb5009, routeros-crs320, cloudflare, github)
```

Changes go through a PR; CI runs `nix flake check` on the in-cluster runner. [`AGENTS.md`](AGENTS.md) has the full conventions.
