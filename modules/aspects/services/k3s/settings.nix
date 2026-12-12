# The cluster a k3s node belongs to.
{ lib, ... }:
{
  den.aspects.services.k3s.settings.clusterName = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    # Read by host policies, which can't use hasAspect: resolving it needs those policies.
    description = "Name of the den.clusters entry this k3s node belongs to; null on a non-k3s host";
  };
}
