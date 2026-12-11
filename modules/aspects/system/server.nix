# srvos server profile and housekeeping for the headless fleet hosts.
{ inputs, ... }:
{
  den.aspects.system.server.nixos =
    { lib, ... }:
    {
      imports = [ inputs.srvos.nixosModules.server ];

      # LVM would activate volume groups guests created on the zvols.
      services.lvm.enable = lib.mkDefault false;

      nix.gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 14d";
      };
    };
}
