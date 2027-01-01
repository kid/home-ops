# The prd cluster's k3s server, which also holds the data pool (tank).
{
  den,
  config,
  ...
}:
let
  k3sCidr = config.den.fleet.networks.K3s.cidr;
  trustedCidr = config.den.fleet.networks.Trusted.cidr;
  fw13WireguardAddress = config.den.aspects.rb5009.routerosInputs.wireguard.inputs.peers.fw13.address;
in
{
  den.hosts.x86_64-linux.k3s-prd-0 = {
    system-access-groups = [ "admins" ];
    settings.system.disk.zfs.device = "/dev/disk/by-id/nvme-WD_BLACK_SN850X_1000GB_22518J459213";
    # `power` pins it at 1.2 GHz, too slow for the whole cluster.
    settings.system.power-saving.cpuEpp = "balance_power";
    settings.services.k3s.clusterName = "prd";
  };

  den.devices.k3s-prd-0.interfaces = [
    {
      network = "K3s";
      hostNum = 40;
      mac = "74:56:3c:69:1e:30";
      # networkd leaves an unset MTU as it is.
      mtu = 1500;
    }
  ];

  den.devices.k3s-prd-0-pikvm.interfaces = [
    {
      network = "Management";
      hostNum = config.den.devices.k3s-prd-0.oobHostNum;
      mac = "dc:a6:32:06:69:9a";
    }
  ];

  # Through Cilium's host firewall, which replaces the NixOS one on a k3s node.
  den.aspects.k3s-prd-0.firewall-ports =
    { host, ... }:
    [
      {
        port = 2049;
        protocol = "TCP";
        description = "NFS";
        fromCIDR = [
          k3sCidr
          trustedCidr
        ];
        # The other k3s nodes' kubelets mount the exports: CIDR rules don't match remote-node.
        from = [ "remote-node" ];
        cluster = host.settings.services.k3s.clusterName;
      }
      # rpcbind and mountd: only `showmount -e`, NFSv4 mounts need just 2049.
      {
        port = 111;
        protocol = "TCP";
        description = "rpcbind";
        fromCIDR = [ trustedCidr ];
        cluster = host.settings.services.k3s.clusterName;
      }
      {
        port = 20048;
        protocol = "TCP";
        description = "NFS mountd";
        fromCIDR = [ trustedCidr ];
        cluster = host.settings.services.k3s.clusterName;
      }
      {
        port = 631;
        protocol = "TCP";
        description = "IPP";
        fromCIDR = [ trustedCidr ];
        cluster = host.settings.services.k3s.clusterName;
      }
      {
        port = 5000;
        protocol = "TCP";
        description = "Nix binary cache";
        fromCIDR = [
          k3sCidr
          trustedCidr
          "${fw13WireguardAddress}/32"
        ];
        # The other k3s nodes: CIDR rules don't match remote-node.
        from = [ "remote-node" ];
        cluster = host.settings.services.k3s.clusterName;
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
      exported = lib.filter (e: e.nfs or false) app-datasets;
      backupOf = dataset: "tank/backups/${lib.removePrefix "zroot/" dataset}";
      snapshotted = lib.filter (e: e ? sanoid) app-datasets;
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
      # i915 loads HuC through GuC for low-power encode.
      hardware.enableRedistributableFirmware = true;

      srvos.boot.consoles = [ "tty0" ];

      networking.hostId = "317406f6";

      networking.hostName = "k3s-prd-0";
      networking.useDHCP = false;

      i18n.defaultLocale = "en_US.UTF-8";

      # The containerd zfs snapshotter's datasets must never carry snapshots.
      services.zfs.autoSnapshot.enable = false;

      # Keep in sync with the workstations' substituters.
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

      sops.secrets.harmonia-sign-key = {
        sopsFile = ../../../secrets/hosts/k3s-prd-0/harmonia-sign-key.sops;
        format = "binary";
      };
      services.harmonia.cache = {
        enable = true;
        signKeyPaths = [ config.sops.secrets.harmonia-sign-key.path ];
      };
      nix.gc.options = lib.mkForce "--delete-older-than 30d";

      # Keep tank's metadata cached so polls don't spin its disks up.
      boot.extraModprobeConfig = ''
        options zfs zfs_arc_max=${toString (12 * 1024 * 1024 * 1024)} zfs_arc_sys_free=${
          toString (2 * 1024 * 1024 * 1024)
        } zfs_arc_meta_balance=2000
      '';

      # cAdvisor's `zfs list` every 10 s reads tank's metadata and spins its disks up;
      # answer it from statfs for tank's datasets instead. cAdvisor lists mounts only
      # at start, so a since-destroyed snapshot gets zfs's error without a pool lookup.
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
                echo "cannot open '$ds': dataset does not exist" >&2
                exit 1
                ;;
            esac
          fi
          exec ${config.boot.zfs.package}/bin/zfs "$@"
        '')
      ];

      services.udev.extraRules = ''
        # The EPC timer is volatile, so reapply every boot.
        ACTION=="add", SUBSYSTEM=="block", ENV{DEVTYPE}=="disk", ATTR{queue/rotational}=="1", RUN+="${pkgs.hdparm}/bin/hdparm -S 241 /dev/%k"
      '';

      # Logs what spins the tank disks up: `journalctl -u disk-command-trace`.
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
              // Read before nsecs: another CPU may update it in between, and now - last would wrap.
              $last = @lastio;
              $now = nsecs;
              if ($now > $last + 300000000000) {
                printf("first disk %s after %ds; tank callers in the last 30 s:\n", args.rwbs, ($now - $last) / 1000000000);
                print(@recent);
              }
              @lastio = $now;
            }'
        '';
      };

      # Never change its properties or `zpool upgrade` it: TrueNAS must still import it.
      boot.zfs.extraPools = [ "tank" ];

      disko.zfs.settings.ignoredDatasets = [
        "tank"
        "tank/*"
      ];

      # USB printer shared with the Trusted VLAN by URL (mDNS doesn't cross VLANs).
      # Started at boot: a socket-activated start answers before postStart creates the queue.
      services.printing = {
        enable = true;
        startWhenNeeded = false;
        stateless = true;
        drivers = [ pkgs.brlaser ];
        # On a dual-stack socket IPv4 clients arrive as ::ffff:a.b.c.d and miss the Allow rules.
        listenAddresses = [ "0.0.0.0:631" ];
        allowFrom = [
          "localhost"
          trustedCidr
        ];
        defaultShared = true;
        # cupsd answers 400 to an unknown Host.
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

      # tank read-only to the Trusted VLAN; crossmnt follows its child datasets.
      services.nfs.server = {
        enable = true;
        mountdPort = 20048;
        exports =
          map exportOf exported
          ++ map (path: "${path} ${trustedCidr}(ro,crossmnt,no_subtree_check)\n") [
            "/tank/library"
            "/tank/downloads"
            "/tank/backups"
          ]
          |> builtins.concatStringsSep "";
      };

      # On the NVMe pool, not tank, whose disks spin down.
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
      # New datasets are mounted after tmpfiles ran, so disko-zfs sets ownership too.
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
      # tank keeps autoSnapshot off; only these are snapshotted.
      services.sanoid = lib.mkIf (snapshotted != [ ]) {
        enable = true;
        datasets = (snapshotted |> map (e: lib.nameValuePair e.dataset e.sanoid) |> lib.listToAttrs) // {
          "tank/library" = {
            recursive = "zfs";
            autosnap = true;
            autoprune = true;
            hourly = 0;
            daily = 30;
            monthly = 0;
            yearly = 0;
          };
        };
        # Every run lists all pools' snapshots and wakes tank: run once, just before syncoid.
        interval = "*-*-* 20:55:00 Europe/Brussels";
      };
      services.syncoid = lib.mkIf (snapshotted != [ ]) {
        enable = true;
        # When Plex usually has tank's disks spinning anyway.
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
              # zfs receive creates no missing parent.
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
      services.nfs.settings.nfsd.vers3 = false;
    };

  den.aspects.k3s-prd-0.persist.directories = [ "/var/lib/nfs" ];

  den.aspects.k3s-prd-0.includes = [
    den.aspects.profiles.server
    den.aspects.system.disk.zfs
    den.aspects.system.impermanence
    den.aspects.system.power-saving
    den.aspects.services.k3s.server
    den.aspects.services.k3s.token
    den.aspects.services.k3s.cilium
    den.aspects.services.k3s.bootstrap
    den.aspects.services.k3s.external-secrets
    den.aspects.services.k3s.zfs-localpv
  ];

  fleet.colmena.deployment.k3s-prd-0 = {
    targetHost = config.den.devices.k3s-prd-0.address;
    # CI already builds every PR's toplevel in this host's store.
    buildOnTarget = true;
  };
}
