# kid/home-ops-private on GitHub, in the `github` tofu stack
# (modules/fleet/stacks/github.nix): the private repository swapped in for
# home-ops' ./private stub (modules/flake/private.nix), with home-ops'
# repository settings (_repository.nix). The account is on GitHub Free, where
# a private repository gets no ruleset, Pages, wiki or auto-merge. The
# repository was created by hand; the import block adopts it.
_: {
  den.aspects.github.home-ops-private.tofu = {
    resource.github_repository.home_ops_private = import ./_repository.nix // {
      name = "home-ops-private";
      visibility = "private";
      has_wiki = false;
      allow_auto_merge = false;
    };

    import = [
      {
        to = "github_repository.home_ops_private";
        id = "home-ops-private";
      }
    ];
  };
}
