# The old node1 (Ryzen 3900X, IPMI) on the K3s VLAN, not yet a k3s node: first
# tune its power draw. Its device entry is in modules/inventory/devices.nix.
{ den, config, ... }:
{
  den.hosts.x86_64-linux.k3s-prd-1 = {
    system-access-groups = [ "admins" ];
    settings.system.disk.zfs.device = "/dev/disk/by-id/nvme-Force_MP510_21368248000129171009";
    # The MP510 drops off the bus in L1 substates since BIOS L1.79C.
    settings.system.power-saving.aspmPolicy = "powersave";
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
  };

  den.aspects.k3s-prd-1.includes = [
    den.aspects.profiles.server
    den.aspects.system.disk.zfs
    den.aspects.system.impermanence
    den.aspects.system.power-saving
  ];

  fleet.colmena.deployment.k3s-prd-1.targetHost = config.den.devices.k3s-prd-1.address;
}
