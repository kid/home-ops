# The `github` tofu stack (generated/stacks/github): this repository's own
# GitHub settings, Pages and branch rules, and its private companion
# kid/home-ops-private's settings, which no cluster owns.
{ den, ... }:
{
  den.tofuStacks.github = { };

  den.aspects.github.includes = [
    den.aspects.github.home-ops
    den.aspects.github.home-ops-private
  ];
}
