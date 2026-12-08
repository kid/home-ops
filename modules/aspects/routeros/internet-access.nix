# Turns den.networks.<name>.internetAccess into a `firewall` quirk fragment.
{ lib, den, ... }:
{
  den.aspects.routeros.internet-access.firewall =
    { network, ... }:
    lib.optional (network.internetAccess != null) {
      network = network.name;
      forward = [
        (
          {
            action = "accept";
            out_interface_list = "WAN";
            comment = "Allow WAN";
          }
          // lib.optionalAttrs (!network.internetAccess) { disabled = true; }
        )
      ];
    };

  den.schema.network.includes = [ den.aspects.routeros.internet-access ];
}
