{
  den,
  config,
  inputs,
  ...
}:
{
  den.hosts.x86_64-linux.node1 = {
    system-access-groups = [ "admins" ];
    settings.disk.zfs.device = "/dev/disk/by-id/nvme-Force_MP510_21368248000129171009";
  };

  den.devices = {
    node1 = {
      interfaces = [
        {
          network = "Servers";
          hostNum = 11;
          mac = "d0:50:99:fe:51:b5";
        }
      ];
    };
    node1-ipmi = {
      interfaces = [
        {
          network = "Management";
          hostNum = (den.networks.Servers.vlanId * 256) + 11;
          mac = "d0:50:99:f7:ee:15";
        }
      ];
    };
  };

  den.aspects.node1.nixos = {
    imports = [ inputs.srvos.nixosModules.mixins-latest-zfs-kernel ];

    boot.loader.efi.canTouchEfiVariables = true;
    hardware.enableRedistributableFirmware = true;
    hardware.cpu.amd.updateMicrocode = true;

    # IPMI Serial-over-LAN; systemd puts the serial getty on the last console=.
    srvos.boot.consoles = [
      "tty0"
      "ttyS1,115200n8"
    ];

    # The pool's hostid.
    networking.hostId = "795500d2";

    networking.hostName = "node1";
    networking.useDHCP = false;

    i18n.defaultLocale = "en_US.UTF-8";

    # The containerd zfs snapshotter's datasets must never carry snapshots.
    services.zfs.autoSnapshot.enable = false;
  };

  den.aspects.node1.includes = [
    den.aspects.profiles.server
    den.aspects.disk.zfs
    den.aspects.impermanence
    den.aspects.power-saving
  ];

  fleet.colmena.deployment.node1.targetHost = config.den.devices.node1.address;
}
