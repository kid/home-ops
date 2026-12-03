# OpenTofu providers of the tofu stacks, fetched from the OpenTofu registry by
# tofunix. `hash` covers the registry's download metadata for the version, so
# `nix run .#rehash-changed-pins` refreshes it after a Renovate bump. Every
# typed provider is imported into every stack (tofunix generates its options
# from each one's schema), so they all land in the stack's required_providers.
# An `untyped` one is only installed, for a module a stack calls to use.
{
  cloudflare = {
    owner = "cloudflare";
    repo = "cloudflare";
    # renovate: datasource=terraform-provider depName=cloudflare/cloudflare
    version = "5.29.0";
    hash = "sha256-8HVnJ+r105auPyrw/N03vkvnL+vU1P/Rz3wR+UMBCek=";
  };
  onepassword = {
    owner = "1Password";
    repo = "onepassword";
    # renovate: datasource=terraform-provider depName=1Password/onepassword
    version = "3.5.0";
    hash = "sha256-wlZOQD8tXJdlwZ3nJh+LZrnx4GRi3qcidLwINiGd3kY=";
    # A cgo binary, linked against /lib64/ld-linux-x86-64.so.2.
    patchElf = true;
  };
  random = {
    owner = "hashicorp";
    repo = "random";
    # renovate: datasource=terraform-provider depName=hashicorp/random
    version = "3.9.1";
    hash = "sha256-RwRhybe8XwBqrVsr+kHtTq/OszZe/v4JfmBKSkk7psU=";
  };
  # Decrypts the repo's sops files a stack needs (the WireGuard PSKs,
  # modules/aspects/routeros/wireguard.nix), with the user's own age key.
  sops = {
    owner = "carlpett";
    repo = "sops";
    # renovate: datasource=terraform-provider depName=carlpett/sops
    version = "1.4.1";
    hash = "sha256-AlnuMNkmsTTRVI7VVoC8q7y64zx/+K833RtgEFK8A2s=";
  };
  github = {
    owner = "integrations";
    repo = "github";
    # renovate: datasource=terraform-provider depName=integrations/github
    version = "6.13.0";
    hash = "sha256-wKA8MUvOe68xZe+RCCG06HNcfnxOEDg3U2tT1stSLps=";
  };
  routeros = {
    owner = "terraform-routeros";
    repo = "routeros";
    # renovate: datasource=terraform-provider depName=terraform-routeros/routeros
    version = "1.99.1";
    hash = "sha256-JH34oqdFSq1l7fdBlITOuILzCipFPrmae2Mk56aDG1Q=";
  };
  # RouterOS BGP (modules/aspects/kubernetes/cilium/bgp.nix) goes through this one
  # rather than terraform-routeros/routeros, whose BGP creates RouterOS rejects
  # (terraform-routeros/terraform-provider-routeros#959). Not on the OpenTofu
  # registry: `sha256` is each platform's release zip's, as
  # registry.terraform.io publishes it. Untyped (the stack's `untyped.*`
  # blocks): its resource types share terraform-routeros's `routeros_`
  # prefix, so the two can't both have tofunix options.
  routeros-ebogdum = {
    owner = "ebogdum";
    repo = "routeros";
    registry = "registry.terraform.io";
    untyped = true;
    # renovate: datasource=terraform-provider depName=ebogdum/routeros
    version = "4.0.1";
    sha256 = {
      linux_amd64 = "7d9e4fc7dfdbe457bdb9ef884163748b923f52615a1b5d256268f26491368950";
      darwin_arm64 = "f9759a0637324e967e45e56854f20e8bc71d24159c4697fe5102b32ba6acd5b1";
    };
  };
}
