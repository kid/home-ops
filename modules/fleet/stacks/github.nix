# The `github` tofu stack: this repository's and kid/home-ops-private's GitHub settings.
{ den, ... }:
{
  den.tofuStacks.github = { };

  den.aspects.github.includes = [
    den.aspects.github.home-ops
    den.aspects.github.home-ops-private
  ];
}
