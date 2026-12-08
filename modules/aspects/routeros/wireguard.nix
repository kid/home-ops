# WireGuard remote access on a RouterOS device, plus its IP Cloud DDNS name.
# Every peer has a preshared key, for post-quantum safety. Its sops path is
# repo-relative: `just tofu` runs tofu in the stack's directory.
{ lib, ... }:
{
  den.aspects.routeros.wireguard.tofu =
    { routerosDevice, ... }:
    let
      inherit (routerosDevice.aspect.routerosInputs.wireguard) inputs;
      interface = "\${routeros_interface_wireguard.wireguard.name}";
    in
    {
      resource.routeros_interface_wireguard.wireguard = {
        name = inputs.interface_name;
        inherit (inputs) listen_port;
        mtu = "1420";
      };

      resource.routeros_ip_address.wireguard = {
        inherit (inputs) address;
        inherit interface;
      };

      resource.routeros_interface_list_member.wireguard = {
        inherit interface;
        list = inputs.interface_list;
      };

      locals.wireguard_peers = lib.mapAttrs (_: peer: {
        inherit (peer) public_key preshared_key_file;
        address = "${peer.address}/32";
      }) inputs.peers;

      data.sops_file.wireguard_psk = {
        for_each = "\${local.wireguard_peers}";
        source_file = "\${path.cwd}/../../../../\${each.value.preshared_key_file}";
        input_type = "raw";
      };

      moved =
        lib.attrNames inputs.peers
        |> map (name: {
          from = "routeros_interface_wireguard_peer.wireguard_${name}";
          to = "routeros_interface_wireguard_peer.wireguard[\"${name}\"]";
        });

      resource.routeros_interface_wireguard_peer.wireguard = {
        for_each = "\${local.wireguard_peers}";
        inherit interface;
        public_key = "\${each.value.public_key}";
        preshared_key = "\${trimspace(data.sops_file.wireguard_psk[each.key].raw)}";
        allowed_address = [ "\${each.value.address}" ];
        comment = "\${each.key}";
        is_responder = true;
      };

      resource.routeros_ip_cloud.wireguard = {
        ddns_enabled = "yes";
        update_time = "false";
      };

      output.wireguard_public_key.value = "\${routeros_interface_wireguard.wireguard.public_key}";

      output.ip_cloud_dns_name = {
        value = "\${routeros_ip_cloud.wireguard.dns_name}";
        precondition = [
          {
            condition = ''''${routeros_ip_cloud.wireguard.dns_name != null && routeros_ip_cloud.wireguard.dns_name != ""}'';
            error_message = "IP Cloud has not registered a DNS name yet; re-run apply in a minute.";
          }
        ];
      };
    };
}
