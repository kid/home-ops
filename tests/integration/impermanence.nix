# VM tests of den.aspects.system.impermanence on both disk layouts (zfs and btrfs),
# installed by disko's installTest and booted twice.
{
  pkgs,
  inputs,
  modulesTree,
}:
let
  inherit (pkgs) lib;

  # Python statements of a `with subtest` body, each line indented under it.
  indent =
    s:
    s
    |> lib.removeSuffix "\n"
    |> lib.splitString "\n"
    |> lib.concatMapStrings (l: "    ${l}\n");

  testScript =
    { rootChecks, persistSource }:
    ''
      def boot():
          machine.wait_for_unit("multi-user.target")

      boot()

      with subtest("the initrd rolled the root back"):
      ${indent rootChecks}

      machine_id = machine.succeed("cat /etc/machine-id")
      host_key = machine.succeed("cat /etc/ssh/ssh_host_ed25519_key.pub")
      machine.succeed(
          "touch /etc/ephemeral /root/ephemeral /var/lib/kept/canary /var/log/canary /home/canary"
      )
      machine.succeed("sync")
      machine.shutdown()
      machine.start()
      boot()

      with subtest("the root is empty again"):
          machine.fail("test -e /etc/ephemeral")
          machine.fail("test -e /root/ephemeral")

      with subtest("persist, cache and /home survive"):
          machine.succeed("findmnt -no SOURCE /var/lib/kept | grep -qF '${persistSource}'")
          machine.succeed("test -e /var/lib/kept/canary")
          machine.succeed("test -e /var/log/canary")
          machine.succeed("test -e /home/canary")
          assert machine.succeed("cat /etc/machine-id") == machine_id
          assert machine.succeed("cat /etc/ssh/ssh_host_ed25519_key.pub") == host_key
    '';

  zfsScript = testScript {
    rootChecks = ''
      machine.succeed("findmnt -no SOURCE / | grep -qx zroot/local/root")
      machine.succeed("zfs list -H -t snapshot zroot/local/root@empty")
      machine.succeed("journalctl -b -u rollback-root.service | grep -q 'Finished'")
    '';
    persistSource = "zroot/local/persist";
  };

  btrfsScript = testScript {
    rootChecks = ''
      machine.succeed("findmnt -no SOURCE / | grep -qF '[/@/root]'")
      machine.succeed("journalctl -b -u rollback-root.service | grep -q 'Finished'")
    '';
    # A bind mount's SOURCE carries its subdirectory: /dev/vda2[/@/persist/var/lib/kept].
    persistSource = "[/@/persist/";
  };

  fixture =
    { den, ... }:
    {
      den.hosts.x86_64-linux = {
        imp = {
          # Only a test node, not a nixosConfigurations output.
          intoAttr = [ ];
          # installTest swaps in the test VM's own disks.
          settings.system.disk.zfs.device = "/dev/disk/by-id/fixture";
        };

        impb = {
          intoAttr = [ ];
          settings.system.disk.btrfs = {
            device = "/dev/disk/by-id/fixture";
            subvolumePrefix = "@/";
          };
        };
      };

      den.aspects.imp = {
        includes = [
          den.aspects.profiles.server
          den.aspects.system.disk.zfs
          den.aspects.system.impermanence
        ];

        persist.directories = [ "/var/lib/kept" ];

        nixos = {
          networking.hostName = "imp";
          networking.hostId = "8425e349";
          disko.tests.extraChecks = zfsScript;
          # Its pre-switch diff queries the store database, empty under /mnt.
          srvos.update-diff.enable = false;
        };
      };

      den.aspects.impb = {
        includes = [
          den.aspects.profiles.server
          den.aspects.system.disk.btrfs
          den.aspects.system.impermanence
        ];

        persist.directories = [ "/var/lib/kept" ];

        nixos = {
          networking.hostName = "impb";
          disko.tests.extraChecks = btrfsScript;
          srvos.update-diff.enable = false;
        };
      };
    };

  hosts =
    (inputs.flake-parts.lib.evalFlakeModule { inherit inputs; } {
      imports = [
        modulesTree
        fixture
      ];
    }).config.den.hosts.x86_64-linux;

  nixosFor =
    host:
    inputs.nixpkgs.lib.nixosSystem {
      modules = [
        host.mainModule
        { nixpkgs.pkgs = pkgs; }
      ];
    };
in
{
  impermanence-zfs-rollback = (nixosFor hosts.imp).config.system.build.installTest;
  impermanence-btrfs-rollback = (nixosFor hosts.impb).config.system.build.installTest;
}
