# The prd cluster's only k3s server, on bare metal (the former node0), which
# also holds the data pool (tank) and serves kopiur's local repository over NFS.
# Installed with nixos-anywhere, updated with `colmena apply --on k3s-prd-0`.
{
  den,
  config,
  ...
}:
let
  k3sCidr = config.den.fleet.networks.K3s.cidr;
  trustedCidr = config.den.fleet.networks.Trusted.cidr;
  # fw13's address on rb5009's WireGuard, away from home.
  fw13WireguardAddress = config.den.aspects.rb5009.routerosInputs.wireguard.inputs.peers.fw13.address;
in
{
  den.hosts.x86_64-linux.k3s-prd-0 = {
    system-access-groups = [ "admins" ];
    settings.disk.zfs.device = "/dev/disk/by-id/nvme-WD_BLACK_SN850X_1000GB_22518J459213";
    # Runs the whole prd cluster on 4 cores: `power` pinned it at 1.2 GHz.
    settings.power-saving.cpuEpp = "balance_power";
    settings.k3s.clusterName = "prd";
  };

  # One NIC, untagged on K3s at the cluster's API address.
  den.devices.k3s-prd-0.interfaces = [
    {
      network = "K3s";
      hostNum = 40;
      mac = "74:56:3c:69:1e:30";
      # Explicit: networkd leaves an unset MTU as it is, so a switch alone
      # wouldn't undo the 9000 the former jumbo Storage VLAN needed.
      mtu = 1500;
    }
  ];

  # NFS for the K3s VLAN (the exports below), IPP for the Trusted one (the
  # printer below) and the binary cache for the workstations (harmonia below),
  # through Cilium's host firewall
  # (modules/aspects/kubernetes/cilium/host-firewall.nix), which replaces the NixOS
  # one on a k3s node. NFSv4 only: nothing but 2049. Its own pods' mounts
  # come from this host itself and never reach the firewall.
  den.aspects.k3s-prd-0.firewall-ports =
    { host, ... }:
    [
      {
        port = 2049;
        protocol = "TCP";
        description = "NFS";
        fromCIDR = [ k3sCidr ];
        cluster = host.settings.k3s.clusterName;
      }
      {
        port = 631;
        protocol = "TCP";
        description = "IPP";
        fromCIDR = [ trustedCidr ];
        cluster = host.settings.k3s.clusterName;
      }
      {
        port = 5000;
        protocol = "TCP";
        description = "Nix binary cache";
        fromCIDR = [
          trustedCidr
          "${fw13WireguardAddress}/32"
        ];
        cluster = host.settings.k3s.clusterName;
      }
    ];

  den.aspects.k3s-prd-0.nixos =
    {
      config,
      pkgs,
      lib,
      app-datasets ? [ ],
      k3s-nodes ? [ ],
      ...
    }:
    let
      # An export with a `writer` cluster (the app-datasets quirk) is only
      # exported to its nodes' addresses, read-write.
      exportOf =
        e:
        let
          options = access: "(${access},insecure,no_subtree_check)";
          clients =
            if e ? writer then
              map (address: address + options "rw") (writersOf e)
            else
              [ (k3sCidr + options "rw") ];
        in
        "${e.path} ${builtins.concatStringsSep " " clients}\n";
      writersOf =
        e:
        k3s-nodes
        |> lib.filter (n: n.cluster == e.writer && n.address != null)
        |> map (n: n.address)
        |> lib.unique;
      # The app datasets k3s-prd-0 also exports over NFS (their `nfs`).
      exported = lib.filter (e: e.nfs or false) app-datasets;
      # Where syncoid keeps a copy of a snapshotted dataset: the same path on
      # tank, under tank/backups.
      backupOf = dataset: "tank/backups/${lib.removePrefix "zroot/" dataset}";
      snapshotted = lib.filter (e: e ? sanoid) app-datasets;
      # A dataset's ancestors below zroot, down to its parent.
      ancestorsOf =
        dataset:
        let
          parts = lib.splitString "/" dataset;
        in
        lib.genList (i: parts |> lib.take (i + 2) |> lib.concatStringsSep "/") (lib.length parts - 2);
    in
    {
      boot.loader.efi.canTouchEfiVariables = true;
      hardware.cpu.intel.updateMicrocode = true;
      # The iGPU's DMC, GuC and HuC blobs (linux-firmware). Mainline i915's
      # default on Alder Lake-S (enable_guc=2) loads HuC through GuC, which
      # the media engine needs for low-power encode; no kernel parameter.
      hardware.enableRedistributableFirmware = true;

      # No UART on this board (pikvm uses HDMI): srvos's ttyS0 console
      # leaves a serial getty failing and restarting every 10s.
      srvos.boot.consoles = [ "tty0" ];

      networking.hostId = "317406f6";

      networking.hostName = "k3s-prd-0";
      networking.useDHCP = false;

      i18n.defaultLocale = "en_US.UTF-8";

      # tank had no snapshot tasks under TrueNAS; srvos's default would
      # snapshot every tank dataset, and the containerd zfs snapshotter's
      # datasets must never carry snapshots of their own.
      services.zfs.autoSnapshot.enable = false;

      # home-ops' CI builds the workstation hosts on the in-cluster runner,
      # which this daemon doesn't trust: it may only add substituters listed
      # here, and their paths only verify against keys this daemon trusts. The
      # caches vulkan and fw13 substitute from beyond the base ones; keep in sync.
      nix.settings = {
        trusted-substituters = [
          "https://nix-community.cachix.org"
          "https://devenv.cachix.org"
          "https://nix-gaming.cachix.org"
          "https://nix-cache.tokidoki.dev/tokidoki"
          "https://umbriel.cachix.org"
          "https://noctalia.cachix.org"
          "https://cache.numtide.com"
        ];
        extra-trusted-public-keys = [
          "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
          "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw="
          "nix-gaming.cachix.org-1:nbjlureqMbRAxR1gJ/f3hxemL9svXaZF/Ees8vCUUs4="
          "tokidoki:MD4VWt3kK8Fmz3jkiGoNRJIW31/QAm7l1Dcgz2Xa4hk="
          "umbriel.cachix.org-1:JfNq/2yg2S6D6z4Z2dVSZrZlDPQTKtexB6GAVLD98nw="
          "noctalia.cachix.org-1:pCOR47nnMEo5thcxNDtzWpOxNFQsBRglJzxWPp3dkU4="
          "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
        ];
      };

      # Serves this store, CI's builds of every host included, as the
      # workstations' binary cache (modules/aspects/system/workstation/nix.nix),
      # signing each path as it serves it. Plain HTTP: the paths are built from
      # public sources and their signatures carry the integrity; fw13 comes in
      # over WireGuard when away. The key's public half is
      # secrets/hosts/k3s-prd-0/harmonia-sign-key.pub.
      sops.secrets.harmonia-sign-key = {
        sopsFile = ../../../secrets/hosts/k3s-prd-0/harmonia-sign-key.sops;
        format = "binary";
      };
      services.harmonia.cache = {
        enable = true;
        signKeyPaths = [ config.sops.secrets.harmonia-sign-key.path ];
      };
      # Profile generations only: unrooted paths, CI's outputs included, go
      # on every weekly run regardless (modules/aspects/system/server.nix).
      nix.gc.options = lib.mkForce "--delete-older-than 30d";

      # Pods use up to ~21 GiB of the 31 (once, during a night of CI and
      # backups; under 18 otherwise), so the ARC may grow to 12 GiB but
      # shrinks to keep 2 GiB free. Metadata is weighted over data: when
      # tank's metadata leaves the ARC, the next poll that needs it spins its
      # disks up (zfs_arc_meta_balance, default 500).
      boot.extraModprobeConfig = ''
        options zfs zfs_arc_max=${toString (12 * 1024 * 1024 * 1024)} zfs_arc_sys_free=${
          toString (2 * 1024 * 1024 * 1024)
        } zfs_arc_meta_balance=2000
      '';

      # The kubelet's cAdvisor runs `zfs list -Hp -o used,available,usedbydataset`
      # for every mounted dataset every 10 s, which reads the pool's metadata:
      # when the ARC has dropped tank's, that spins its disks up. tank's
      # datasets get statfs instead, which the mounted dataset answers from
      # memory (their `used` is then what the dataset itself references);
      # everything else, zroot's nodefs and imagefs included, the real zfs.
      systemd.services.k3s.path = lib.mkBefore [
        (pkgs.writeShellScriptBin "zfs" ''
          if [ "$#" = 5 ] && [ "$1 $2 $3 $4" = "list -Hp -o used,available,usedbydataset" ]; then
            ds=$5
            case "$ds" in
              tank | tank/*)
                mnt=
                while IFS= read -r line; do
                  case "$line" in *" - zfs $ds "*) set -- $line; mnt=$5; break ;; esac
                done < /proc/self/mountinfo
                if [ -n "$mnt" ]; then
                  set -- $(${pkgs.coreutils}/bin/stat -f -c '%b %f %a %S' "$mnt")
                  used=$((($1 - $2) * $4))
                  printf '%s\t%s\t%s\n' "$used" "$(($3 * $4))" "$used"
                  exit 0
                fi
                set -- list -Hp -o used,available,usedbydataset "$ds"
                ;;
            esac
          fi
          exec ${config.boot.zfs.package}/bin/zfs "$@"
        '')
      ];

      services.udev.extraRules = ''
        # Spin the tank disks down after 30 minutes idle. On these Exos drives
        # (EPC) this arms the volatile Standby_z timer, so it's reapplied every boot.
        ACTION=="add", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", ATTR{queue/rotational}=="1", RUN+="${pkgs.hdparm}/bin/hdparm -S 241 /dev/%k"
        # No ASPM on the RTL8125 (r8169 leaves it off): with L1 forced on it
        # missed ~4% of received packets, capping Usenet downloads at ~10 MB/s.
      '';

      # Logs what spins the tank disks up: `journalctl -u disk-command-trace`.
      # Every command sent to the SCSI disks except data reads, writes and
      # flushes and disk-power-mode's own standby check; and, for the first
      # read or write after 5 minutes without one, which processes read
      # tank's blocks or wrote to its files in the 30 s before. ZFS issues
      # the disk I/O from its own threads, so the block layer alone can't
      # name them. A wake with neither came from the drive or HBA firmware.
      systemd.services.disk-command-trace = {
        description = "Log what spins the tank disks up";
        wantedBy = [ "multi-user.target" ];
        path = [ pkgs.bpftrace ];
        serviceConfig.Restart = "on-failure";
        script = ''
          # The trace names disks by host:channel:target:lun.
          for d in /sys/class/scsi_disk/*; do echo "''${d##*/} = $(ls "$d/device/block")"; done
          exec bpftrace -q --no-warnings -B line -e '
            tracepoint:scsi:scsi_dispatch_cmd_start
            / args.opcode != 0x08 && args.opcode != 0x0a && args.opcode != 0x28 && args.opcode != 0x2a
              && args.opcode != 0x88 && args.opcode != 0x8a && args.opcode != 0x35 && args.opcode != 0x91 /
            {
              $c = (uint8 *)args.cmnd;
              // The ATA command inside an ATA PASS-THROUGH (16 or 12).
              $ata = args.opcode == 0x85 ? $c[14] : (args.opcode == 0xa1 ? $c[9] : (uint8)0);
              if (!(curtask->real_parent->comm == "disk-power-mode" && ($ata == 0xe5 || $ata == 0xec))) {
                printf("%d:%d:%d:%d scsi=%02x ata=%02x %s[%d] parent=%s[%d]\n",
                  args.host_no, args.channel, args.id, args.lun, args.opcode, $ata,
                  comm, pid, curtask->real_parent->comm, curtask->real_parent->tgid);
              }
            }

            // A block read that misses the ARC, in the reading process.
            kprobe:zio_read / str(((spa_t *)arg1)->spa_name) == "tank" / {
              @recent[comm, curtask->real_parent->comm, cgroup_path(cgroup), "read"] = count();
            }
            kprobe:zfs_write {
              $vfs = (struct zfsvfs *)((struct znode *)arg0)->z_inode.i_sb->s_fs_info;
              if (str($vfs->z_os->os_spa->spa_name) == "tank") {
                @recent[comm, curtask->real_parent->comm, cgroup_path(cgroup), "write"] = count();
              }
            }
            interval:s:30 { clear(@recent); }

            // sd* (major 8): the tank disks.
            tracepoint:block:block_rq_issue
            / (args.dev >> 20) == 8 && (args.rwbs[0] == 82 || args.rwbs[0] == 87) /
            {
              $idle = (nsecs - (uint64)@lastio) / 1000000000;
              if ($idle > 300) {
                printf("first disk %s after %ds; tank callers in the last 30 s:\n", args.rwbs, $idle);
                print(@recent);
              }
              @lastio = nsecs;
            }'
        '';
      };

      # The library's undo, in place of the media apps' recycle bins: their
      # health checks write a test file into the bin every 6 hours, which
      # spun the disks up. Once a day, the first time the tank disks are
      # already spinning (disk-power-mode's file, which never wakes them),
      # snapshot tank/library if anything changed since the last one. A file
      # replaced or deleted is in the last snapshot taken before that unless
      # it arrived the same day. A snapshot goes 30 days after the next one,
      # so whatever it alone holds stays restorable for at least 30 days
      # after it was deleted: `ls /tank/library/<x>/.zfs/snapshot`. Done for
      # the day is kept in /run: each check reads tank's metadata, which
      # restarts the disks' idle timer if the ARC has dropped it.
      systemd.services.library-snapshot = {
        description = "Snapshot tank/library daily while its disks are spinning";
        startAt = "*:0/5";
        path = [
          config.boot.zfs.package
          pkgs.gawk
        ];
        serviceConfig = {
          Type = "oneshot";
          RuntimeDirectory = "library-snapshot";
          RuntimeDirectoryPreserve = true;
        };
        script = ''
          ds=tank/library
          prom=/run/node-exporter/disk-power-mode.prom
          done=/run/library-snapshot/done
          today=$(date -u +%F)
          [ "$(cat "$done" 2>/dev/null)" != "$today" ] || exit 0
          # Rewritten every minute: an older file says nothing about the disks.
          if [ ! -e "$prom" ] || [ $(($(date +%s) - $(stat -c %Y "$prom"))) -gt 180 ]; then
            echo "$prom is missing or stale"
            exit 1
          fi
          if grep -q '} 0$' "$prom"; then exit 0; fi

          snapshots=$(zfs list -H -p -t snapshot -o name,creation -s creation -d 1 "$ds" | grep '@library-' || true)
          # The datasets only: each snapshot's own `written` is what it holds.
          written=$(zfs get -H -p -r -t filesystem -o value written "$ds" | awk '{ s += $1 } END { print s }')
          if [ -z "$snapshots" ] || [ "$written" -gt 0 ]; then
            name="$ds@library-$(date -u +%Y%m%d-%H%M%S)"
            zfs snapshot -r "$name"
            echo "took $name: $written bytes written since the last one"
            snapshots=$(printf '%s\n%s\t%s\n' "$snapshots" "$name" "$(date +%s)")
          fi

          # Destroy each snapshot whose successor is over 30 days old.
          printf '%s\n' "$snapshots" \
            | awk -v cutoff=$(($(date +%s) - 30 * 86400)) \
              '$1 ~ /@library-/ { if (prev != "" && $2 < cutoff) print prev; prev = $1 }' \
            | while read -r snap; do
              zfs destroy -r "$snap"
              echo "destroyed $snap"
            done
          echo "$today" > "$done"
        '';
      };

      # The data pool, moved from the TrueNAS VM. Never change its properties
      # or `zpool upgrade` it: TrueNAS 25.10 must still import it as the
      # rollback.
      boot.zfs.extraPools = [ "tank" ];

      # disko-zfs manages only zroot; it would list every tank dataset as one
      # to destroy (it never runs destroys, but a later version might).
      disko.zfs.settings.ignoredDatasets = [
        "tank"
        "tank/*"
      ];

      # The Brother HL-2030 on USB, shared with the Trusted VLAN as
      # ipp://k3s-prd-0.k3s.home.kidibox.net/printers/HL-2030. mDNS doesn't
      # cross VLANs: clients add it by that URL (IPP Everywhere, the server
      # renders for brlaser). Stateless: the queue below is recreated on every
      # start, so nothing to persist; a reboot drops pending jobs. Started at
      # boot, not on the first connection: cups' postStart creates the queue,
      # and a socket-activated start answers that client before it exists.
      services.printing = {
        enable = true;
        startWhenNeeded = false;
        stateless = true;
        drivers = [ pkgs.brlaser ];
        # IPv4 only: on `*:631` (a dual-stack socket) IPv4 clients arrive as
        # ::ffff:a.b.c.d, which cupsd's IPv4 Allow rules never match (403).
        listenAddresses = [ "0.0.0.0:631" ];
        allowFrom = [
          "localhost"
          trustedCidr
        ];
        defaultShared = true;
        # cupsd answers 400 to a Host it doesn't know as its own: by
        # default only its hostname and addresses.
        extraConf = "ServerAlias k3s-prd-0.${den.networks.K3s.domain}";
      };
      hardware.printers = {
        ensureDefaultPrinter = "HL-2030";
        ensurePrinters = [
          {
            name = "HL-2030";
            deviceUri = "usb://Brother/HL-2030%20series?serial=H0J141728";
            model = "drv:///brlaser.drv/br2030.ppd";
            ppdOptions.PageSize = "A4";
          }
        ];
      };

      services.nfs.server = {
        enable = true;
        exports = exported |> map exportOf |> builtins.concatStringsSep "";
      };

      # The apps' own datasets (the app-datasets quirk), on the NVMe pool, not
      # tank, whose disks spin down. zroot/clusters sets the mountpoint and the
      # rest inherit it, so `zfs create` mounts each at its path; the levels
      # in between don't mount.
      disko.zfs.settings.datasets =
        let
          inherited = app-datasets |> lib.concatMap (e: ancestorsOf e.dataset) |> lib.unique;
        in
        lib.genAttrs inherited (_: {
          properties.canmount = "off";
        })
        // lib.optionalAttrs (app-datasets != [ ]) {
          "zroot/clusters".properties = {
            mountpoint = "/srv/clusters";
            canmount = "off";
          };
        }
        // (
          app-datasets
          |> map (
            e:
            lib.nameValuePair e.dataset {
              properties = {
                atime = "off";
              }
              // e.properties or { };
            }
          )
          |> lib.listToAttrs
        );
      assertions =
        map (e: {
          assertion =
            lib.hasPrefix "zroot/clusters/" e.dataset
            && e.path == "/srv/${lib.removePrefix "zroot/" e.dataset}";
          message = "app-datasets: ${e.dataset} must sit under zroot/clusters and be mounted at its inherited mountpoint, not ${e.path}";
        }) app-datasets
        ++ (
          app-datasets
          |> lib.filter (e: e ? writer)
          |> map (e: {
            assertion = (e.nfs or false) && writersOf e != [ ];
            message = "app-datasets: ${e.dataset} is writable by cluster ${e.writer}, which needs `nfs = true` and k3s nodes with an address in den.devices";
          })
        );
      # Exported with root_squash: the apps run as root, so the server sees
      # nobody. At boot tmpfiles sets this once zfs-mount has run; on the
      # switch that creates a dataset, `zfs create` mounts it inside
      # disko-zfs, so disko-zfs sets it there too.
      systemd.tmpfiles.rules = map (e: "d ${e.path} 0750 nobody nogroup -") exported;
      systemd.services.disko-zfs.serviceConfig.ExecStartPost = lib.mkIf (exported != [ ]) (
        pkgs.writeShellScript "nfs-exports-owner" (
          exported
          |> map (e: ''
            if ${pkgs.util-linux}/bin/mountpoint -q ${e.path}; then
              chown nobody:nogroup ${e.path}
              chmod 0750 ${e.path}
            fi
          '')
          |> lib.concatStrings
        )
      );
      # Snapshots only the app datasets that ask for them (their `sanoid` entry), so
      # autoSnapshot stays off for tank. sanoid's cache needs no persistence.
      services.sanoid = lib.mkIf (snapshotted != [ ]) {
        enable = true;
        datasets = snapshotted |> map (e: lib.nameValuePair e.dataset e.sanoid) |> lib.listToAttrs;
        # Every run lists every pool's snapshots (`zfs get -r` with no dataset),
        # tank's included, which woke its disks hourly. Only dailies are kept,
        # so one run suffices: just before syncoid, which wakes them anyway
        # and then copies the fresh daily.
        interval = "*-*-* 20:55:00 Europe/Brussels";
      };
      # Copies those snapshots to tank daily, off the NVMe pool: only sanoid's
      # (no sync snapshot of its own), and the copy keeps the same ones. The
      # copy is readonly and never mounted. Nothing here touches tank's own
      # properties: syncoid's zfs allow lands on tank/backups' datasets, which
      # it creates as needed. No state to persist: a local syncoid keeps none.
      services.syncoid = lib.mkIf (snapshotted != [ ]) {
        enable = true;
        # In the evening, when Plex usually has tank's disks spinning anyway.
        # The host runs on UTC; the timer follows local time across DST.
        interval = "*-*-* 21:00:00 Europe/Brussels";
        commonArgs = [
          "--no-sync-snap"
          "--delete-target-snapshots"
        ];
        commands =
          snapshotted
          |> map (
            e:
            let
              target = backupOf e.dataset;
              # zfs receive creates no missing parent; tank/backups/clusters/...
              # down to the target's parent, none of them mounted.
              parents = lib.genList (
                i:
                target
                |> lib.splitString "/"
                |> lib.take (i + 2)
                |> lib.concatStringsSep "/"
              ) (lib.length (lib.splitString "/" target) - 2);
            in
            lib.nameValuePair e.dataset {
              inherit target;
              recvOptions = "u o readonly=on o canmount=noauto";
              # Without its own sync snapshots, syncoid only reads the source.
              localSourceAllow = [
                "hold"
                "send"
              ];
              localTargetAllow = [
                "create"
                "mount"
                "receive"
                "rollback"
                "destroy"
                "readonly"
                "canmount"
              ];
              service.serviceConfig.ExecStartPre = lib.mkBefore [
                "+${
                  pkgs.writeShellScript "syncoid-parents" (
                    parents
                    |> map (d: ''
                      /run/booted-system/sw/bin/zfs list ${d} >/dev/null 2>&1 \
                        || /run/booted-system/sw/bin/zfs create -o canmount=off ${d}
                    '')
                    |> lib.concatStrings
                  )
                }"
              ];
            }
          )
          |> lib.listToAttrs;
      };
      # NFSv4 only; the kubelet negotiates 4.2.
      services.nfs.settings.nfsd.vers3 = false;
    };

  # nfsd's client records (nfsdcld): without them, after a reboot the
  # NFSv4 clients can't reclaim their open state and locks in the grace period.
  den.aspects.k3s-prd-0.persist.directories = [ "/var/lib/nfs" ];

  den.aspects.k3s-prd-0.includes = [
    den.aspects.profiles.server
    den.aspects.disk.zfs
    den.aspects.impermanence
    den.aspects.power-saving
    den.aspects.k3s.server
    den.aspects.k3s.token
    den.aspects.k3s.cilium
    den.aspects.k3s.bootstrap
    den.aspects.k3s.external-secrets
    den.aspects.k3s.zfs-localpv-node
  ];

  fleet.colmena.deployment.k3s-prd-0 = {
    targetHost = config.den.devices.k3s-prd-0.address;
    # CI (the in-cluster runner) builds every PR's toplevel in this host's
    # store, so building here instead of locally is mostly a lookup.
    buildOnTarget = true;
  };
}
