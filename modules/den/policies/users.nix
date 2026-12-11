# Access-control resolution: a user resolves onto a host iff the closure of its
# groups meets the host's gates plus the fleet's.
{
  lib,
  den,
  config,
  ...
}:
let
  inherit (den.lib.policy) resolve;
  inherit (config.den) accessGroups fleet;

  closure =
    direct:
    builtins.genericClosure {
      startSet = map (key: { inherit key; }) direct;
      operator =
        { key }:
        accessGroups
        |> lib.filterAttrs (_: g: lib.elem key g.members)
        |> lib.mapAttrsToList (name: _: { key = name; });
    }
    |> map (g: g.key);

  acl = {
    inherit closure;
    labelled = label: groups: lib.filter (g: lib.elem label accessGroups.${g}.labels) groups;
    admits = gates: user: user.groups |> closure |> lib.any (g: lib.elem g gates);
    gatesFor = target: fleet.system-access-groups ++ target.system-access-groups;
  };
in
{
  config._module.args.acl = acl;

  config.den.policies.acl-users =
    { host, fleet, ... }:
    let
      # den's host merge doesn't enum-check list elements.
      unknown = lib.subtractLists (builtins.attrNames accessGroups) host.system-access-groups;
      gates =
        if unknown == [ ] then
          fleet.system-access-groups ++ host.system-access-groups
        else
          throw "den.hosts.${host.system}.${host.name}.system-access-groups: undefined den.accessGroups ${lib.concatStringsSep ", " unknown}";
    in
    config.den.users.registry
    |> builtins.attrValues
    |> lib.filter (acl.admits gates)
    |> map (user: resolve.to "user" { inherit user; });

  # den stops enabling user-aspects by default after 2027-01-01 (denful/den#694).
  config.den.schema.host.includes = [
    den.policies.acl-users
    den.batteries.user-aspects
  ];
  config.den.schema.host.excludes = [ den.policies.host-to-users ];

  # Content aspects need { host, user } context, which only exists at the user scope.
  config.den.schema.user.includes = [
    den.aspects.system.users.define
    den.aspects.system.users.ssh-keys
  ];
}
