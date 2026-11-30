# The `github` tofu stack (generated/stacks/github): this repository's own
# GitHub settings, Pages and branch rules, which no cluster owns.
{ den, ... }:
{
  den.tofuStacks.github = { };

  den.aspects.github.includes = [
    den.aspects.github.home-ops
  ];
}
