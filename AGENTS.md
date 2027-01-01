# Repository Guidelines

## Project Overview

`home-ops` is a homelab monorepo, and everything in it is generated from one Nix flake. Each den aspect is a flake-parts module under `modules/`. Those modules describe:

- NixOS hosts, deployed with colmena
- the k3s cluster `prd`, rendered to plain YAML by nixidy and applied by Flux
- RouterOS devices and cloud resources, applied with OpenTofu (one tofunix stack per cluster, RouterOS device and the fleet)
- secrets (SOPS for bootstrap secrets, 1Password for everything else)

Merging to `main` is a production deploy. Direct pushes to `main` are rejected, so every change goes through a PR. That ruleset (signed commits, merge commits only, the `checks` CI job), the repository's settings and its GitHub Pages are the `github` tofu stack, in `modules/aspects/github/home-ops.nix`; `home-ops-private.nix` applies the same repository settings (`_repository.nix`) to kid/home-ops-private, without a ruleset (a private repository on GitHub Free has none).

## Architecture & Data Flow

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

- **Entry point.** `flake.nix` calls `flake-parts.lib.mkFlake` with `import-tree ./modules`, so every `.nix` file under `modules/` is a module. Files whose names start with `_` (e.g. `_ros-lib.nix`) are helpers that other files import; they are not loaded as modules.
- **Den topology.** Scopes nest as flake → fleet → {network, routerosDevice, cluster, host, tofuStack} (`modules/den/policies/fleet.nix`); `den.fleet` holds the base domain, the supernet networks are carved from (`den.fleet.networks` resolves their CIDRs) and fleet-wide login gates. The entity schemas are in `modules/den/schema/`.
- **Quirks.** Cross-aspect channels collect values from many aspects into one place. They are registered in `modules/den/quirks/`; the main ones are `persist`, `cache`, `datasets`, `firewall`, `firewall-ports`, `generated-secrets`, `app-datasets` and `k3s-nodes`. For example, `modules/den/policies/pipes.nix` gathers firewall rules onto the RouterOS devices and k3s nodes onto their cluster.
- **Aspect classes.** An aspect's content keys say what it produces: `nixos`, `k8s-manifests` or `tofu` (resources in the tofu stack of the cluster, RouterOS device or named stack it's part of).
- **Shared data.** These files are the single source of truth, so reuse them instead of hardcoding values:
    - `modules/inventory/networks.nix`: VLANs, written as `den.networks.<PascalCase>`. The CIDR is derived from `cidrBase`.
    - `modules/inventory/devices.nix`: MAC/IP registry, which feeds DHCP leases, firewall rules, colmena targets and the cabling diagram (`wifi` on an interface, `accessPoint` on a device).
    - `modules/inventory/accessGroups.nix`: groups used for OAuth, POSIX and RouterOS.
- **Kubernetes defaults.** `modules/den/batteries/kubernetes/nixidy-defaults.nix` creates every Namespace (with Pod Security labels) and one Flux `Kustomization-<app>` per app. Apps can set `flux.dependsOn`, `flux.substituteFrom` and `podSecurity.namespaces`. The file also strips Helm labels and throws on non-install Helm hooks.
- **Flux.** Flux syncs the git path `generated/manifests/prd/apps` (see `generated/manifests/prd/flux-operator/FluxInstance-flux.yaml`). Each `Kustomization-<app>` there points at `generated/manifests/prd/<app>/`.
- **App secrets.** Apps get secrets from external-secrets through `ClusterSecretStore` `onepassword` (1Password vault `home-ops-prd`). They are not stored in the repo.

## Key Directories

| Path | Purpose |
|---|---|
| `modules/flake/` | Flake outputs: devshell, formatter, checks, charts loader, flake-file write hooks, `provision-*` apps, colmena, images, integration-test wiring |
| `modules/den/` | den schema, policies, quirks, `lib/` (cidr arithmetic), and the `batteries/` for kubernetes (nixidy) and tofu |
| `modules/inventory/` | Plain data: `fleet`, `networks`, `devices`, `accessGroups`, `routerosGroups` |
| `modules/fleet/hosts/<host>.nix` | One file per host (a folder when it has helpers). `k3s-prd-0.nix` is the server example |
| `modules/fleet/clusters/prd.nix` | Cluster definition. `den.aspects.prd.includes` lists the apps that are enabled |
| `modules/fleet/routeros/*.nix` | One file per RouterOS device, with `routerosInputs.<stack>` |
| `modules/fleet/users/*.nix` | `den.users.registry` entries and each user's own aspect |
| `modules/aspects/profiles/` | Include-only aspects composed by hosts and users: `server`, `desktop`, `workstation` (hosts), `cli` (users) |
| `modules/aspects/system/` | OS aspects (`system.*`): `base`, `server`, `determinate`, `disk`, `impermanence`, `users`, `workstation`, `macos`, `hardware` |
| `modules/aspects/services/` | Service aspects, e.g. `k3s/` (`den.aspects.services.k3s.*`) |
| `modules/aspects/home/` | User-environment aspects (`home.*`): `shell`, `apps`, `ai`, `stylix` |
| `modules/aspects/desktop/` | Linux desktop aspects (`desktop.*`) |
| `modules/aspects/games/`, `modules/aspects/dev/` | `games.*` and `dev.*` aspects |
| `modules/aspects/kubernetes/<namespace>/` | Cluster apps, one folder per Kubernetes namespace, as `den.aspects.kubernetes.<namespace>.<app>.k8s-manifests` (`den.aspects.kubernetes.<app>` when the app is named after its namespace), plus `.tofu` for the cloud resources they need |
| `modules/aspects/routeros/*.nix` | Shared RouterOS stack aspects |
| `charts/<org>/<chart>/default.nix` | Helm chart pins `{ repo; chart; version; chartHash; }`. The charts themselves are not vendored |
| `generated/manifests/<cluster>/` | **Generated** nixidy output, written as `<app>/<Kind>-<name>.yaml` |
| `generated/stacks/clusters/<cluster>/main.tf.json` | **Generated** tofu root module of a cluster, from its aspects' `tofu` content |
| `generated/stacks/routeros/<device>/main.tf.json` | **Generated** tofu root module of a RouterOS device, from `modules/aspects/routeros/*.nix` and the device's `routerosInputs` |
| `generated/stacks/<name>/main.tf.json` | **Generated** tofu root module of a named stack (`den.tofuStacks.<name>`: `cloudflare`, `github`) |
| `generated/diagrams/` | **Generated** fleet views (scope topology, policy resolution, pipe flow, network, summary), from `modules/flake/diagrams.nix` |
| `secrets/` | SOPS files: `hosts/<host>/ssh_host_ed25519_key.*`, `hosts/<host>/age-key.*` (the host's post-quantum age identity, which sops-nix decrypts with), `clusters/prd/*.sops`. Every recipient is `age1pq1…`: users list theirs in `den.users.registry.<user>.ageRecipients`, one per machine (`age-keygen -pq -o ~/.config/sops/age/keys.txt`) |
| `tests/integration/` | NixOS VM tests (`k3s.nix`, `impermanence.nix`) |
| `esphome/` | ESPHome configs, built and flashed by hand. Get secrets with `op inject -i secrets.tpl.yaml -o secrets.yaml` |
| `modules/aspects/home/ai/factory/` | The software factory, installed for the user by `home.ai` (the `factory` skill for omp and Claude Code, the `omp-factory` command, and rex-pack from `pkgs/rex-pack/`), so it runs in any GitHub repository from a Rex pane with `/skill:factory run [<issue>]`. It builds open issues labelled `factory` into PRs, starting its agents (`agents/*.md`) as Claude Code workers through rex-pack with their own config (`~/.config/claude-factory`, signed in once), using the repository's `AGENTS.md` and its check command, with job state in `~/.local/state/omp-factory/`. Test it with `python3 modules/aspects/home/ai/factory/test_factory.py` |

## Development Commands

Run `direnv allow` once; `.envrc` runs `use flake .`. The devshell then provides kubectl, helm, flux, colmena, opentofu, sops, age, secretspec, helmupdater, nixd/nil and other tools.

```sh
nix flake check --print-build-logs           # everything CI gates on
nix build -L .#checks.x86_64-linux.<name>    # manifests | sops-config | tofu | treefmt | nixos-<host>
nix fmt                                      # treefmt

# Regenerate committed outputs (always after changing their Nix sources)
nix run .#write-flake && nix flake lock      # flake.nix, generated/{manifests,stacks}/, .sops.yaml (flake-file write hooks)

# Charts
helmupdater update "<org>/<chart>"           # or: init | update-all | rehash
nix run .#rehash-chart charts/<org>/<chart>/default.nix
nix run .#rehash-changed-pins                # refresh hashes next to Renovate-bumped pins

# Deploy
colmena apply --on <host> [switch|boot]      # tags: k3s, k3s-<cluster>, k3s-server|k3s-agent
colmena apply-local --sudo [switch|boot]     # the host you're on, if it sets allowLocalDeployment (fw13, vulkan)
just tofu clusters-prd plan                  # a tofu stack, keyed by its dir under generated/stacks/, dashed (also routeros-rb5009, routeros-crs320, cloudflare, github); wraps `secretspec run nix run .#tofu-<key>`
just tofu-all plan                           # every tofu stack, in the order of their `tofu.dependsOn`; stops at the first failure
```

To provision a new host, use `nix run .#provision-host-key` and the nixos-anywhere wiring in `modules/flake/nixos-anywhere.nix`. Cluster bootstrap secrets come from `provision-k3s-token` and `provision-cluster-ca`.

## Code Conventions & Common Patterns

- **Never hand-edit generated files.** These are `flake.nix`, `generated/**` and `.sops.yaml`. Edit the Nix source, run `nix run .#write-flake` (flake-file write hooks regenerate every one of them), and commit the source change together with its regenerated output. A check fails if they drift.
- **Flake inputs** are declared next to the module that uses them, as `flake-file.inputs.<name>` (e.g. `modules/aspects/system/disk/zfs/default.nix`). Core inputs are in `modules/flake/inputs.nix`.
- **Module shape.** A module that takes no arguments is written `_: { ... }`. Start each file with a comment explaining why the module exists. Use `lib.`-qualified calls, and `let` bindings for local constants such as pinned tags.
- **Pipe operator.** Write every data pipeline of two or more stages with `|>`: `x |> f |> g a`, never `g a (f x)`. Single applications, `lib.types.*`, and `mkIf`/`optionals`-style wrappers stay plain calls.
- **Aspect naming** follows the path below `modules/aspects/`, joined with dots. A lone file `<dir>/<name>.nix` is `<dir>.<name>`. In a folder, `default.nix` or the file named after the folder defines the folder's aspect, and every other file either adds to it (`workstation/nix.nix`, `cert-manager/tofu.nix`) or defines the child named after the file. `system/disk/zfs/default.nix` is `den.aspects.system.disk.zfs`, `system/disk/zfs/collect.nix` is `den.aspects.system.disk.zfs.collect`, `services/k3s/server.nix` is `den.aspects.services.k3s.server`, `kubernetes/kube-system/cilium/bgp.nix` is `den.aspects.kubernetes.kube-system.cilium.bgp`, `kubernetes/home-assistant/home-assistant.nix` is `den.aspects.kubernetes.home-assistant`.
    - Under `kubernetes/`, the first folder is the app's Kubernetes namespace. An app named after its namespace is the folder's aspect (`kubernetes/home-assistant/home-assistant.nix`, `kubernetes/cert-manager/default.nix`). Any other app is `<namespace>/<app>.nix`, or `<namespace>/<app>/` when it spans several files and shares the namespace (`monitoring/victoria-metrics/`). In a namespace folder holding one such app, its other files add to it: `flux-system/flux.nix` is `den.aspects.kubernetes.flux-system.flux`, `flux-system/mcp.nix` is `den.aspects.kubernetes.flux-system.flux.mcp`.
    - A path segment can't be a den class or quirk name (`darwin`, `nixos`, `firewall`, `persist`, …): den reads that key as content, not a child. That's why the nix-darwin aspects live in `system/macos/`.
    - Settings are declared inside the aspect as `settings.<opt> = lib.mkOption`, and read back as `host.settings.<aspect>.<opt>`.
    - Gate optional behaviour with `host.hasAspect den.aspects.X`.
- **New host.** Create `modules/fleet/hosts/<name>.nix` and set the following (`k3s-prd-0.nix` is the example to copy):
    - `den.hosts.x86_64-linux.<name>` with `system-access-groups` and `settings.*`
    - `den.devices.<name>.interfaces`
    - `den.aspects.<name>.{nixos,includes}`
    - `fleet.colmena.deployment.<name>.targetHost`
- **New Kubernetes app.**
    1. Create `modules/aspects/kubernetes/<namespace>/<app>.nix` (or `<namespace>/default.nix` when the app is named after its namespace) defining `den.aspects.kubernetes.<namespace>.<app>.k8s-manifests = { charts, cluster, images, ... }: { applications.<app> = { namespace; helm.releases.<r> = { chart = charts.<org>.<chart>; values; }; resources.*; }; }`. `modules/aspects/kubernetes/kube-system/coredns.nix` is a good model.
    2. Add the app to `den.aspects.prd.includes` in `modules/fleet/clusters/prd.nix`.
    3. Run `write-flake`.
- **Cluster helpers** are available as `cluster.methods.*`: `netpol` (`mkPolicy`, `tcpUdp`, `scrapeIngress`, `apiserverEgress`), `mkAppHostname`, `mkGeneratedSecret`, `mkKopiurBackup`, `mkOidcAuth` and `mkMediaApp`. Add new ones as `den.clusterMethods.<name> = cluster: ...`.
    - Every app ships its own `ciliumNetworkPolicies`.
- **Persistence.** Root is rolled back to `zroot/local/root@empty` on every boot. To keep state, declare `den.aspects.<x>.persist.{files,directories}` (or `cache.*`); it is collected into `/persist` or `/cache`. Extra ZFS datasets go through the `datasets` quirk.
    - Never bump `system.stateVersion` (`"26.05"`).
- **Tofu resources.** An aspect's `tofu` content (`den.aspects.<x>.tofu = { cluster, ... }: { resource.*; data.*; output.*; }`) is typed by tofunix and merges with the other aspects' into one root module per cluster, RouterOS device or named stack. Resource names carry their aspect's prefix (`cloudflare_account_token.cert_manager_dns`), references between resources are interpolation strings (`"\${type.name.attr}"`), and a data source such as `data.onepassword_vault.home_ops_prd` can be declared by several aspects with the same value.
- **Renovate pins.**
    - Put `# renovate: datasource=<ds> depName=<name>` directly above the `key = "value";` line it pins. Images may be pinned as `"tag@sha256:..."`.
    - A flake input used for manifests is pinned as `github:owner/repo/<40-hex>` inside a module.
    - Renovate ignores `generated/manifests/**`.
- **Formatting.** treefmt runs nixfmt, deadnix, statix, yamlfmt (2-space indent, leading `---`) and `just`. It skips `*.sops.*` and `generated/manifests/**`. `.editorconfig` sets 2-space indent, except Markdown and justfiles (4).
- **Commits** use conventional commits with a scope, e.g. `fix(k3s-prd-0): ...`, `feat(container): update image ...`, `chore(nix): lock file maintenance`, `chore(terraform): ...`.

## Important Files

- `flake.nix` (generated) and `modules/flake/core.nix`, which imports den and flake-file and sets the systems: `x86_64-linux` for every NixOS host, `aarch64-darwin` for the work Mac.
- `modules/flake/files.nix`: the `write-flake` hook syncing `generated/manifests/`, and `checks.manifests`.
- `modules/flake/diagrams.nix`: the `write-flake` hook rendering `generated/diagrams/` with den-diagram (one `den.lib.capture.captureFleet`) and from the inventory (the network page: `den.fleet.networks`, `den.devices`, `den.clusters`, RouterOS ports, and the cabling from each port's `peer = { node; interface ? ; }`, declared on one side of each cable, plus the CAPsMAN Wi-Fi: `accessPoint` devices and `wifi` interfaces), and `checks.diagrams`. Each view is data (`source = style: …`), rendered once as mermaid for GitHub and once per site theme as an SVG for the docs site (`diagrams.site`). No per-entity aspect graphs: unreadable at this fleet's size.
- `modules/flake/docs/`: the MkDocs Material site (`.#docs`, also `checks.docs`, Linux only: mermaid-cli needs nixpkgs' Chromium) over `README.md`, `AGENTS.md`, `charts/README.md` and the diagram views, in gruvbox (the stylix schemes), with `diagrams.js` mounting each SVG under svg-pan-zoom. Preview with `nix run .#docs-serve [port]`. `.github/workflows/docs.yaml` publishes it to GitHub Pages on every push to `main`.
- `modules/flake/formatter.nix`, `devshell.nix`, `charts.nix`, `colmena.nix`, `images.nix`, `integration-tests.nix`, `nixos-checks.nix`, `sops-config.nix`.
- `modules/den/batteries/tofu/`: the `tofu` class, tofunix and its provider pins (`_providers.nix`, rehashed by `rehash-changed-pins`); defines the `tofu-<key>` apps, `checks.tofu` and the flake-file write hook that makes `write-flake` write each `main.tf.json`, on every flake system (tofunix builds provider schemas at eval time, per system; the rendered root module is the same on each). Inspect an evaluated stack at `tofuStacks.<key>.<system>.config.final` (the root module) or `.config.resource.<type>.<name>`, `<key>` being its dir under `generated/stacks/`, dashed (`clusters-prd`, `routeros-rb5009`, `cloudflare`). A pin fetched outside the OpenTofu registry (`sha256`) needs a hash per platform (`linux_amd64`, `darwin_arm64`).
- `modules/den/schema/tofuStacks.nix` and `modules/fleet/stacks/*.nix`: named stacks (`den.tofuStacks.<name>`), for resources no cluster or device owns. A stack's `tofu` content comes from `den.aspects.<name>` and its includes.
- `.renovaterc.json5` and `.renovate/org-inherited-config.json5`: automerge rules, groups, and `postUpgradeTasks`. Renovate runs in-cluster from `modules/aspects/kubernetes/renovate`.
- `secretspec.toml`: credentials pulled from 1Password (`CLOUDFLARE_API_TOKEN`, `OP_SERVICE_ACCOUNT_TOKEN`, the R2 state bucket's `AWS_*`, MCP tokens).
- `charts/README.md`: workflow for chart pins.

## Runtime/Tooling Preferences

- Nix flakes only, with `nixos-unstable`. There is no other package manager, and scripts are `pkgs.writeShellApplication` flake apps rather than files under a `scripts/` directory.
- Use the devshell's tool versions; don't install tools globally.
- tofu always runs through `just`, which wraps `secretspec run`. Never export credentials by hand.
- **Never deploy without the user's explicit approval**, even when an issue or plan lists the deploy steps. Deploying covers `just tofu <stack> apply`, `just switch`/`boot`/`test` and `colmena apply`. Stop at `just tofu <stack> plan` output or a built closure, show it, and wait.
- **Never merge a PR** (`gh pr merge`, in this repo, `kid/terragrunt-infra-catalog` or any other) unless the user tells you to in the conversation. An issue or plan saying "merge it" does not count. The user reviews every PR before it merges.
- Don't apply anything to the cluster with `kubectl apply`, because Flux owns cluster state. Before committing, dry-run the regenerated manifests that changed or are new against the cluster: `{ git diff --name-only --diff-filter=d HEAD -- generated/manifests; git ls-files --others --exclude-standard generated/manifests; } | xargs -I{} printf -- '-f\n{}\n' | xargs -r kubectl diff --server-side --field-manager=kustomize-controller --force-conflicts`. It only reads the cluster. xargs exits 123 for a diff and for an error alike, so read the output: an object the API server rejects prints its error (e.g. `… is invalid: …`) instead of a `diff -u` block. Removed `kustomize.toolkit.fluxcd.io/*` labels in it are noise, Flux adds them at apply. Deleted manifests aren't covered: Flux prunes their objects, so list them with `git diff --name-only --diff-filter=D HEAD -- generated/manifests` and check nothing else depends on them. The Flux MCP `diff_kubernetes_manifest` tool can't do this: its service account is read-only on purpose (it's reachable from the internet), and Kubernetes authorizes a dry-run like a real apply.
- Custom images are Nix-built (`.#images.<name>`, `modules/flake/images.nix`). Manifests refer to them by Nix-hash tag (`.#imageRefs.<name>`), and CI pushes any missing ones with skopeo, so an image must be in the registry before its PR merges.

## Testing & QA

- **CI** (`.github/workflows/nix-flake-check.yaml`) runs only on same-repo PRs, on the in-cluster ARC runner `home-ops`. It:
    1. runs `nix flake check`
    2. pushes any missing images with skopeo
    3. posts a closure diff for `k3s-prd-0` as a sticky PR comment (informational only)
- **Flake checks:** `treefmt`, `manifests`, `diagrams`, `docs`, `tofu`, `sops-config`, `check-flake-file`, and `nixos-<host>` (a toplevel build for each host).
- **There is no** kubeconform, `terraform validate` or `tofu test`. Manifests are validated only by diffing them against the nixidy build; the tofu stack's resources are type-checked by tofunix's options while it evaluates.
- **Integration tests** boot real VMs, take minutes, and are **not** part of `flake check`. Run them by hand when you touch k3s, disk or impermanence:

    ```sh
    nix build -L .#integration-tests.k3s-init-server   # also: k3s-server-count, k3s-renumber, impermanence-zfs-rollback
    ```

- **Adding an integration test:**
    1. Create `tests/integration/<topic>.nix`. It is a function `{ pkgs, inputs, modulesTree }:` returning an attrset of `<topic>-<case>` tests.
    2. Re-evaluate the module tree with `inputs.flake-parts.lib.evalFlakeModule`, using a fixture host that sets `intoAttr = [ ];`.
    3. Take each node's module from `config.den.hosts.x86_64-linux.<name>.mainModule`.
    4. Generate any secrets with a throwaway age key at build time. Never commit keys.
    5. Register the file with `// import ../../tests/integration/<topic>.nix args` in `modules/flake/integration-tests.nix`.
- **Minimum before a PR:** `nix flake check`. It fails on unformatted code and on every stale generated file; fix those with `nix fmt` or `nix run .#write-flake`. Also run the relevant integration test when changing host or k3s modules.
