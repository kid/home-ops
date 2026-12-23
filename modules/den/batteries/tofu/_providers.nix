# OpenTofu providers of the tofu stacks; `nix run .#rehash-changed-pins` refreshes `hash` after a bump.
{
  cloudflare = {
    owner = "cloudflare";
    repo = "cloudflare";
    # renovate: datasource=terraform-provider depName=cloudflare/cloudflare
    version = "5.30.0";
    hash = "sha256-2xCU5WAZP4d3CdFaOR0j0gp57vAYo7YFTkfNnxXcRlY=";
  };
  onepassword = {
    owner = "1Password";
    repo = "onepassword";
    # renovate: datasource=terraform-provider depName=1Password/onepassword
    version = "3.5.0";
    hash = "sha256-wlZOQD8tXJdlwZ3nJh+LZrnx4GRi3qcidLwINiGd3kY=";
    patchElf = true;
  };
  random = {
    owner = "hashicorp";
    repo = "random";
    # renovate: datasource=terraform-provider depName=hashicorp/random
    version = "3.9.1";
    hash = "sha256-RwRhybe8XwBqrVsr+kHtTq/OszZe/v4JfmBKSkk7psU=";
  };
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
  # Fork of terraform-routeros/routeros. Only on registry.terraform.io, but addressed as
  # registry.opentofu.org/forthal/routeros: tofunix's schema build only finds providers there.
  routeros = {
    owner = "forthal";
    repo = "routeros";
    # renovate: datasource=terraform-provider depName=forthal/routeros
    version = "2.4.0";
    sha256 = {
      linux_amd64 = "36f17ceddd42efd44263271e04ee1a26fe1d9b79e63d8e30b6696f13e4223b15";
      darwin_arm64 = "4d1fa55a8fab557e0c0442671a25c809bd105af1e80ac034ec77db4161768d03";
    };
  };
  # terraform-routeros's BGP creates fail (terraform-routeros/terraform-provider-routeros#959).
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
