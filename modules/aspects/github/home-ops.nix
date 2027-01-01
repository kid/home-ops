# kid/home-ops on GitHub: repository settings, Pages and the default branch's
# ruleset. The token comes from `gh auth token`.
_:
let
  owner = "kid";
  repository = "home-ops";
  # Reports the `checks` job.
  githubActionsAppId = 15368;
  # The built-in repository admin role.
  adminRoleId = 5;
  # The Renovate GitHub App, which automerges into the default branch.
  renovateAppId = 5000368;
  # The machine user of the Rex server on the cluster: it pushes branches and
  # opens PRs, but is no bypass actor, so it can't update the default branch.
  rexMachineUser = "kid-rex";
in
{
  den.aspects.github.home-ops.tofu = {
    provider.github.default.owner = owner;

    resource.github_repository.home_ops = import ./_repository.nix // {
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
      has_wiki = true;
      allow_auto_merge = true;
    };

    resource.github_repository_collaborator.rex = {
      repository = "\${github_repository.home_ops.name}";
      username = rexMachineUser;
      permission = "push";
    };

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
        {
          actor_id = renovateAppId;
          actor_type = "Integration";
          bypass_mode = "always";
        }
      ];
      rules = {
        deletion = true;
        update = true;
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
