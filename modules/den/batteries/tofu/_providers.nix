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
    version = "2.21.0";
    sha256 = {
      linux_amd64 = "a973286d53b7c8ee04ab34629c594545c9ba0641536c295d7d3785a99a057443";
      darwin_arm64 = "575b77b7abe3ae45110cbf568f88370b0a17178ce01406061496de5ff55aa777";
    };
  };
}
