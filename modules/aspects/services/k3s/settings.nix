# The cluster a k3s node belongs to.
{ lib, ... }:
{
  den.aspects.k3s.settings.clusterName = lib.mkOption {
    type = lib.types.str;
    description = "Name of the den.clusters entry this k3s node belongs to";
  };
}
