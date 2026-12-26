# Pinned Helm charts

Each `charts/<org>/<chart>/default.nix` pins one Helm chart directly in
this repo — `{ repo; chart; version; chartHash; }` — instead of relying on
nixhelm's own chart index. `modules/flake/charts.nix` loads this directory
tree and fetches each entry into a chart derivation, exposed as
`chartsDerivations.<system>.<org>.<chart>` and consumed by
the aspects under `modules/aspects/kubernetes/` as `charts.<org>.<chart>`.

Add or update a pin with nixhelm's `helmupdater` CLI, available in the
devshell:

```console
helmupdater init "<repo-url>" "<org>/<chart-name>"   # add a new pin
helmupdater update "<org>/<chart-name>"              # bump one pin's version + hash
helmupdater update-all                               # bump every pin
helmupdater rehash "<org>/<chart-name>"               # recompute hash only
```

After bumping, run `nix run .#write-flake` and commit both the
`charts/` change and the regenerated `generated/manifests/prd/` output together —
`checks.manifests` fails otherwise. Renovate does this on its own: the
in-cluster renovate-operator (`modules/aspects/kubernetes/renovate`) bumps each pin's `version`, then
`postUpgradeTasks` (`.renovaterc.json5`) runs `rehash-changed-pins` (which
calls `rehash-chart`, i.e. `helmupdater rehash`, for every bumped chart) and `write-flake`,
and opens a PR with the changelog.
