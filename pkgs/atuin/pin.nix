# Atuin's release, shared by the sync server's image (modules/aspects/kubernetes/atuin) and
# the client built from it (package.nix), so one Renovate PR bumps both.
# `nix run .#rehash-changed-pins` refreshes the hashes after a bump.
{
  # renovate: datasource=docker depName=ghcr.io/atuinsh/atuin
  tag = "18.30.1@sha256:cb1f6d50ff8f2be295f6668a5823d0e770d36e286277eaa6532fd8a6d3b349d7";
  srcHash = "sha256-ICVi3ya7edDHcrM5RFtE2vJYPJ+Ao/82AF01iM3TtGM=";
  cargoHash = "sha256-2hhh3+w9UvY3mNg/R3myO/x4OPKHohMxYwDmhmnYhco=";
}
