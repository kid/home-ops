# Host power-saving; no NIC energy-efficient-ethernet (compatibility risk on trunk NICs).
{ lib, ... }:
{
  den.aspects.system.power-saving = {
    settings.cpuEpp = lib.mkOption {
      type = lib.types.enum [
        "power"
        "balance_power"
        "balance_performance"
        "performance"
      ];
      default = "power";
      description = ''
        CPU energy/performance preference (HWP/CPPC). `power` holds an i3-12100
        at ~1.2 GHz even when fully busy: too slow for a host whose pods keep it
        loaded.
      '';
    };

    settings.aspmPolicy = lib.mkOption {
      type = lib.types.enum [
        "powersave"
        "powersupersave"
      ];
      default = "powersupersave";
      description = ''
        Kernel PCIe ASPM policy. `powersave` leaves out the L1 substates
        `powersupersave` adds, for devices that hang in them.
      '';
    };

    nixos =
      { host, ... }:
      {
        boot.kernelParams = [
          "amd_pstate=active"
          # The default policy keeps the BIOS's ASPM setup, which blocks enabling it through sysfs.
          "pcie_aspm.policy=${host.settings.system.power-saving.aspmPolicy}"
        ];
        powerManagement.cpuFreqGovernor = "powersave";

        systemd.services.cpu-epp = {
          description = "Set the CPU energy/performance preference to ${host.settings.system.power-saving.cpuEpp}";
          after = [ "cpufreq.service" ];
          wantedBy = [ "multi-user.target" ];
          serviceConfig.Type = "oneshot";
          script = ''
            for f in /sys/devices/system/cpu/cpu*/cpufreq/energy_performance_preference; do
              echo ${host.settings.system.power-saving.cpuEpp} > "$f"
            done
          '';
        };

        boot.kernel.sysctl = {
          "kernel.nmi_watchdog" = 0;
          "vm.dirty_writeback_centisecs" = 1500;
        };
        services.udev.extraRules = ''
          ACTION=="add", SUBSYSTEM=="pci", ATTR{power/control}="auto"
          ACTION=="add", SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{power/control}="auto"
          ACTION=="add", SUBSYSTEM=="scsi", ENV{DEVTYPE}=="scsi_device", ATTR{type}=="0", ATTR{power/control}="auto"
        '';
      };
  };
}
