# Applies the `datasets` quirk through disko-zfs, plus fileSystems entries for
# datasets with a mountpoint (disko-zfs makes none), mirrored into vmWithDisko.
{
  den.aspects.system.disk.zfs.collect.nixos =
    { datasets, lib, ... }:
    let
      merged = lib.foldl' lib.recursiveUpdate { } datasets;

      # x-systemd.after: on a switch, local-fs-pre.target is long reached.
      mountedFileSystems =
        merged
        |> lib.filterAttrs (_: v: v ? mountpoint)
        |> lib.mapAttrs' (
          name: v:
          lib.nameValuePair v.mountpoint {
            device = name;
            fsType = "zfs";
            options = [ "x-systemd.after=disko-zfs.service" ];
          }
        );
    in
    {
      disko.zfs.settings.datasets = lib.mapAttrs (_: v: { properties = v.properties or { }; }) merged;

      fileSystems = mountedFileSystems;

      virtualisation.vmVariantWithDisko.virtualisation.fileSystems = mountedFileSystems;
    };
}
