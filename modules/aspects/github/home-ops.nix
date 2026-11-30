# kid/home-ops on GitHub, in the `github` tofu stack
# (modules/fleet/stacks/github.nix): repository settings, GitHub Pages for
# the docs site (published by .github/workflows/docs.yaml) and the default
# branch's ruleset. The repository and the ruleset were created by hand and
# are adopted with import blocks; the token comes from `gh auth token` on
# the machine running tofu.
_:
let
  owner = "kid";
  repository = "home-ops";
  # The `checks` job of .github/workflows/nix-flake-check.yaml, reported by
  # the GitHub Actions app.
  githubActionsAppId = 15368;
  # The built-in repository admin role.
  adminRoleId = 5;
in
{
  den.aspects.github.home-ops.tofu = {
    provider.github.default.owner = owner;

    import = [
      {
        to = "github_repository.home_ops";
        id = repository;
      }
      {
        to = "github_repository_ruleset.home_ops_default";
        id = "${repository}:15569112";
      }
    ];

    resource.github_repository.home_ops = {
      name = repository;
      description = "My homelab, generated from one Nix flake";
      homepage_url = "https://${owner}.github.io/${repository}/";
      topics = [
        "homelab"
        "nixos"
        "kubernetes"
        "k3s"
        "flux"
        "gitops"
        "opentofu"
        "mikrotik"
      ];
      visibility = "public";

      has_issues = true;
      has_projects = true;
      has_wiki = true;

      # Merge commits only, titled and described from the PR, so each PR's
      # signed commits land unchanged on main (the ruleset requires both).
      allow_merge_commit = true;
      allow_squash_merge = false;
      allow_rebase_merge = false;
      merge_commit_title = "PR_TITLE";
      merge_commit_message = "PR_BODY";
      # Unused with squash merges off, but GitHub keeps them: pinned to what
      # it has, not the provider's defaults.
      squash_merge_commit_title = "PR_TITLE";
      squash_merge_commit_message = "PR_BODY";
      allow_auto_merge = true;
      delete_branch_on_merge = true;

      archive_on_destroy = true;
      lifecycle.prevent_destroy = true;
    };

    # Published by the Actions workflow, not from a branch.
    resource.github_repository_pages.home_ops = {
      repository = "\${github_repository.home_ops.name}";
      build_type = "workflow";
    };

    resource.github_repository_ruleset.home_ops_default = {
      name = "default";
      repository = "\${github_repository.home_ops.name}";
      target = "branch";
      enforcement = "active";
      conditions.ref_name = {
        include = [ "~DEFAULT_BRANCH" ];
        exclude = [ ];
      };
      bypass_actors = [
        {
          actor_id = adminRoleId;
          actor_type = "RepositoryRole";
          bypass_mode = "always";
        }
      ];
      rules = {
        deletion = true;
        non_fast_forward = true;
        required_signatures = true;
        pull_request = {
          required_approving_review_count = 0;
          dismiss_stale_reviews_on_push = false;
          require_code_owner_review = false;
          require_last_push_approval = false;
          required_review_thread_resolution = false;
          allowed_merge_methods = [ "merge" ];
        };
        required_status_checks = {
          strict_required_status_checks_policy = false;
          do_not_enforce_on_create = false;
          required_check = [
            {
              context = "checks";
              integration_id = githubActionsAppId;
            }
          ];
        };
      };
    };
  };
}
