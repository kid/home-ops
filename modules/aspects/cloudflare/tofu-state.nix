# The R2 bucket every tofu stack keeps its state in (see the backend in
# modules/den/batteries/tofu/tofu.nix), its access token, and the
# "Cloudflare - tofu state" 1Password item secretspec.toml reads the backend's
# credentials from. This stack's own state lives in the bucket too, so the
# bucket was imported rather than created, and can't be destroyed from here.
_:
let
  # Also den.clusters.prd.cloudflare.accountId.
  accountId = "fadfc390b1e5fb0ce019b9f7a8917d42";
  bucket = "terragrunt";
  jurisdiction = "eu";
in
{
  den.aspects.cloudflare.tofu-state.tofu = {
    data.onepassword_vault.home_ops.name = "home-ops";

    data.cloudflare_account_api_token_permission_groups_list.r2_write = {
      account_id = accountId;
      name = "Workers%20R2%20Storage%20Bucket%20Item%20Write";
    };

    # Created by hand before the stacks existed. A no-op once it's in state.
    import = [
      {
        to = "cloudflare_r2_bucket.tofu_state";
        id = "${accountId}/${bucket}/${jurisdiction}";
      }
    ];

    resource.cloudflare_r2_bucket.tofu_state = {
      account_id = accountId;
      name = bucket;
      inherit jurisdiction;
      lifecycle.prevent_destroy = true;
    };

    resource.cloudflare_account_token.tofu_state = {
      account_id = accountId;
      name = "tofu-state@home-ops";
      policies = [
        {
          effect = "allow";
          permission_groups = [
            { id = "\${data.cloudflare_account_api_token_permission_groups_list.r2_write.result[0].id}"; }
          ];
          resources = builtins.toJSON {
            "com.cloudflare.edge.r2.bucket.${accountId}_${jurisdiction}_${bucket}" = "*";
          };
        }
      ];
    };

    # R2's S3 credentials are the token's ID and the SHA-256 of its value.
    resource.onepassword_item.tofu_state = {
      vault = "\${data.onepassword_vault.home_ops.uuid}";
      title = "Cloudflare - tofu state";
      category = "secure_note";
      section = [
        {
          label = "credentials";
          field = [
            {
              label = "access-key-id";
              type = "STRING";
              value = "\${cloudflare_account_token.tofu_state.id}";
            }
            {
              label = "secret-access-key";
              type = "CONCEALED";
              value = "\${sha256(cloudflare_account_token.tofu_state.value)}";
            }
            {
              label = "endpoint";
              type = "URL";
              value = "https://${accountId}.${jurisdiction}.r2.cloudflarestorage.com";
            }
          ];
        }
      ];
    };
  };
}
