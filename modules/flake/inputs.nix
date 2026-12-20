# Core flake inputs.
_: {
  flake-file.description = "home-ops";

  flake-file.inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };

    # Pinned by rev so Renovate bumps it in its own PR: a den regression then
    # doesn't hold back the rest of lock file maintenance.
    den.url = "github:denful/den/5c062cd1d6267ee5c1b008386522e8a3c262472d";

    flake-file.url = "github:denful/flake-file";

    import-tree.url = "github:vic/import-tree";

    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # den's home-manager battery reads inputs.home-manager.
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
}
