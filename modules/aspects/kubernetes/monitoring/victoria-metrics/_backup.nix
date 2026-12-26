# A component's claim backed up to kopiur's local repository only (too big and
# easily rebuilt for r2), and restored from it when the claim is created.
{
  den,
  lib,
  cluster,
  claim,
}:
let
  backup =
    if cluster.includesAspect den.aspects.kubernetes.kopiur-system.kopiur then
      cluster.methods.mkKopiurBackup {
        name = claim;
        existingClaim = claim;
        r2 = false;
      }
    else
      { };
in
{
  # The application's part: the claim's SnapshotPolicy, schedule and Restore.
  module = lib.optionalAttrs (backup != { }) {
    flux.dependsOn = [ "kopiur-config" ];
    resources = backup;
  };

  # spec.storage is read only when the claim is created.
  restoredFrom = lib.optionalAttrs (backup.restores or { } ? ${claim}) {
    dataSourceRef = {
      apiGroup = "kopiur.home-operations.com";
      kind = "Restore";
      name = claim;
    };
  };
}
