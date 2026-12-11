# OpenRGB's daemon for the RGB controllers, its profiles kept across root wipes.
_: {
  den.aspects.system.hardware.openrgb = {
    persist.directories = [ "/var/lib/OpenRGB" ];

    nixos.services.hardware.openrgb.enable = true;
  };
}
