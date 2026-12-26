# Exports each rotational disk's ATA power mode to node-exporter's textfile collector.
# `-d sat` skips the device-type probe, which would wake a sleeping drive.
{ config, den, ... }:
let
  dir = "/run/node-exporter";
in
{
  den.aspects.services.k3s.disk-power-mode.nixos =
    {
      host,
      lib,
      pkgs,
      ...
    }:
    let
      cluster = config.den.clusters.${host.settings.services.k3s.clusterName};
    in
    lib.mkIf (cluster.includesAspect den.aspects.kubernetes.monitoring.victoria-metrics) {
      # Every node, disks or not: a missing directory is a scrape error.
      systemd.tmpfiles.rules = [ "d ${dir} 0755 root root -" ];

      systemd.services.disk-power-mode = {
        description = "Write the rotational disks' power mode for node-exporter";
        startAt = "minutely";
        path = [
          pkgs.jq
          pkgs.smartmontools
        ];
        serviceConfig.Type = "oneshot";
        script = ''
          shopt -s nullglob
          out=${dir}/disk-power-mode.prom
          {
            echo '# HELP node_disk_ata_power_mode ATA power mode, read without waking the disk: 0 standby, 0x80-0x83 idle, 0xff active or idle.'
            echo '# TYPE node_disk_ata_power_mode gauge'
            for sys in /sys/block/sd*; do
              [ "$(cat "$sys/queue/rotational")" = 1 ] || continue
              dev=''${sys#/sys/block/}
              # Exit status 2 is "in standby", with power_mode still reported.
              { smartctl -d sat -n standby -j -i "/dev/$dev" || true; } \
                | jq -r --arg dev "$dev" \
                  '.power_mode.ata_value // empty | "node_disk_ata_power_mode{device=\"\($dev)\"} \(.)"'
            done
          } > "$out.tmp"
          mv "$out.tmp" "$out"
        '';
      };
    };
}
