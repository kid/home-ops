# A k3s agent for the prd cluster on the old node1 (Ryzen 3900X, IPMI), to take
# CPU-bound pods off k3s-prd-0. Its device entry is in modules/inventory/devices.nix.
{ den, config, ... }:
{
  den.hosts.x86_64-linux.k3s-prd-1 = {
    system-access-groups = [ "admins" ];
    settings.system.disk.zfs.device = "/dev/disk/by-id/nvme-Force_MP510_21368248000129171009";
    # The MP510 drops off the bus in L1 substates since BIOS L1.79C.
    settings.system.power-saving.aspmPolicy = "powersave";
    # It's here for CPU: `power` would hold it near its lowest clock.
    settings.system.power-saving.cpuEpp = "balance_power";
    settings.services.k3s = {
      clusterName = "prd";
      agent.serverHost = "k3s-prd-0";
    };
  };

  den.aspects.k3s-prd-1.nixos = {
    boot.loader.efi.canTouchEfiVariables = true;
    hardware.cpu.amd.updateMicrocode = true;
    hardware.enableRedistributableFirmware = true;

    # IPMI Serial-over-LAN; systemd puts the serial getty on the last console=.
    srvos.boot.consoles = [
      "tty0"
      "ttyS1,115200n8"
    ];

    networking.hostId = "1f767fad";

    networking.hostName = "k3s-prd-1";
    networking.useDHCP = false;

    i18n.defaultLocale = "en_US.UTF-8";

    # The containerd zfs snapshotter's datasets must never carry snapshots.
    services.zfs.autoSnapshot.enable = false;
  };

  # No zfs-localpv: volumes stay on k3s-prd-0, so this node can be drained and powered off.
  den.aspects.k3s-prd-1.includes = [
    den.aspects.profiles.server
    den.aspects.system.disk.zfs
    den.aspects.system.impermanence
    den.aspects.system.power-saving
    den.aspects.services.k3s.agent
    den.aspects.services.k3s.cilium
  ];

  fleet.colmena.deployment.k3s-prd-1.targetHost = config.den.devices.k3s-prd-1.address;
}
