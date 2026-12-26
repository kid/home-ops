# The cluster's Cloudflare Tunnel and its connector-token item.
_: {
  den.aspects.kubernetes.cloudflare-tunnel-system.cloudflared.tofu =
    { cluster, ... }:
    let
      accountId = cluster.cloudflare.accountId;
    in
    {
      data.onepassword_vault.home_ops_prd.name = cluster.secrets.onepasswordVault;

      resource.cloudflare_zero_trust_tunnel_cloudflared.cloudflared = {
        account_id = accountId;
        name = "k8s-${cluster.name}";
        config_src = "cloudflare";
      };

      data.cloudflare_zero_trust_tunnel_cloudflared_token.cloudflared = {
        account_id = accountId;
        tunnel_id = "\${cloudflare_zero_trust_tunnel_cloudflared.cloudflared.id}";
      };

      resource.onepassword_item.cloudflared_credentials = {
        vault = "\${data.onepassword_vault.home_ops_prd.uuid}";
        title = "cloudflared-tunnel-credentials";
        category = "secure_note";
        section = [
          {
            label = "credentials";
            field = [
              {
                label = "tunnel-token";
                type = "CONCEALED";
                value = "\${data.cloudflare_zero_trust_tunnel_cloudflared_token.cloudflared.token}";
              }
            ];
          }
        ];
      };

      output.cloudflared_tunnel_id.value = "\${cloudflare_zero_trust_tunnel_cloudflared.cloudflared.id}";
    };
}
