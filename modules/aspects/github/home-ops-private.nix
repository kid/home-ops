# kid/home-ops-private on GitHub. On GitHub Free a private repository gets no
# ruleset, Pages, wiki or auto-merge.
_: {
  den.aspects.github.home-ops-private.tofu = {
    resource.github_repository.home_ops_private = import ./_repository.nix // {
      name = "home-ops-private";
      visibility = "private";
      has_wiki = false;
      allow_auto_merge = false;
      # GitHub drops writes to these while squash merges are off and keeps its defaults here.
      squash_merge_commit_title = "COMMIT_OR_PR_TITLE";
      squash_merge_commit_message = "COMMIT_MESSAGES";
    };
  };
}
