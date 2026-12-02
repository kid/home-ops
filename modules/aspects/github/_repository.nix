# github_repository settings shared by every repository in the `github` tofu
# stack (home-ops.nix, home-ops-private.nix), so they merge PRs the same way.
{
  has_issues = true;
  has_projects = true;

  # Merge commits only, titled and described from the PR, so each PR's
  # signed commits land unchanged on main (home-ops' ruleset requires both).
  allow_merge_commit = true;
  allow_squash_merge = false;
  allow_rebase_merge = false;
  merge_commit_title = "PR_TITLE";
  merge_commit_message = "PR_BODY";
  # Unused with squash merges off, but GitHub keeps them: pinned to what
  # it has, not the provider's defaults.
  squash_merge_commit_title = "PR_TITLE";
  squash_merge_commit_message = "PR_BODY";
  delete_branch_on_merge = true;

  archive_on_destroy = true;
  lifecycle.prevent_destroy = true;
}
