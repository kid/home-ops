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
    version = "3.0.0";
    sha256 = {
      linux_amd64 = "2ec2a1299966857813dfefd8929ae3f95d5a87e60921a6279348744648520cf6";
      darwin_arm64 = "df8b8149952d7481ee38df50fe7931d1a7b6747dbac4cfd201b2f1e60881d640";
    };
  };
}
