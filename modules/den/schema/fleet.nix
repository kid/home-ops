# Fleet entity schema: the single entity every network, RouterOS device,
# cluster, host and named tofu stack resolves under
# (modules/den/policies/fleet.nix). `cidrBase` is the supernet every
# network's own /prefix is carved out of (see modules/den/lib/cidr.nix
# cidrsubnet).
#
# `networks` resolves every den.networks entry and computes its cidr from
# cidrBase/vlanId/prefix. Aspects read `den.fleet.networks.<name>` for
# vlan/cidr data.
{
  lib,
  den,
  config,
  cidrLib,
  ...
}:
let
  # `config` inside the submodule below is the fleet's own resolved config
  # (shadowing this one) — capture the flake-root config here so `default`
  # can still reach config.den.networks.
  rootConfig = config;
in
{
  options.den.fleet = lib.mkOption {
    type = lib.types.submodule (
      { config, ... }:
      {
        options = {
          name = lib.mkOption {
            type = lib.types.str;
            default = "fleet";
            description = "Fleet name";
          };

          domain = lib.mkOption {
            type = lib.types.str;
            description = "Base domain TLD (e.g. home.kidibox.net)";
          };

          cidrBase = lib.mkOption {
            type = lib.types.str;
            description = "Supernet every network carves its /prefix out of";
          };

          system-access-groups = lib.mkOption {
            type = lib.types.listOf (lib.types.enum (builtins.attrNames rootConfig.den.accessGroups));
            default = [ ];
            description = "Login gates for every host, cluster Kanidm and RouterOS device (modules/den/policies/users.nix)";
          };

          networks = lib.mkOption {
            type = lib.types.attrsOf lib.types.raw;
            default =
              let
                basePrefixLength = cidrLib.prefixLength config.cidrBase;
                withComputedCidr =
                  net:
                  let
                    cidr =
                      if !net.routed then
                        null
                      else if net.cidr != null then
                        net.cidr
                      else
                        cidrLib.cidrsubnet config.cidrBase (net.prefix - basePrefixLength) net.vlanId;
                    methods = lib.optionalAttrs (cidr != null) {
                      host = hostnum: cidrLib.cidrhost cidr hostnum;
                    };
                  in
                  net
                  // {
                    inherit cidr methods;
                  }
                  // lib.optionalAttrs (cidr != null) {
                    gateway =
                      if !net.dhcpAdvertiseGateway then
                        null
                      else if net.dhcpGateway != null then
                        net.dhcpGateway
                      else
                        methods.host 1;
                  };
              in
              lib.mapAttrs (_: withComputedCidr) rootConfig.den.networks;
            defaultText = "computed from den.networks";
            description = "Every network, keyed by name, with cidr resolved";
          };

          aspect = lib.mkOption {
            type = lib.types.raw;
            default = den.aspects.fleet;
            defaultText = "den.aspects.fleet";
            description = "Aspect that configures the fleet";
          };
        };
      }
    );
    description = "The fleet entity's data";
  };
}
