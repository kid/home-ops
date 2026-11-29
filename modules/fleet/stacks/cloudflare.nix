# The `cloudflare` tofu stack (generated/stacks/cloudflare): account-wide Cloudflare
# resources no cluster owns.
{ den, ... }:
{
  den.tofuStacks.cloudflare = { };

  den.aspects.cloudflare.includes = [
    den.aspects.cloudflare.dns
    den.aspects.cloudflare.tofu-state
  ];
}
