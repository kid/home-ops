# github_repository settings shared by every repository in the `github` stack.
{
  has_issues = true;
  has_projects = true;

  # Merge commits only, so each PR's signed commits land unchanged on main.
  allow_merge_commit = true;
  allow_squash_merge = false;
  allow_rebase_merge = false;
  merge_commit_title = "PR_TITLE";
  merge_commit_message = "PR_BODY";
  # Unused with squash merges off, but pinned to what GitHub keeps for home-ops.
  squash_merge_commit_title = "PR_TITLE";
  squash_merge_commit_message = "PR_BODY";
  delete_branch_on_merge = true;

  archive_on_destroy = true;
  lifecycle.prevent_destroy = true;
}
