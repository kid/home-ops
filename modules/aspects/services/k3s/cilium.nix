# k3s flags and firewall settings for hosts whose CNI is Cilium.
_: {
  den.aspects.services.k3s.cilium.nixos =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      services.k3s.extraFlags =
        if config.services.k3s.role == "server" then
          [
            "--flannel-backend=none"
            "--disable-network-policy"
            "--disable-kube-proxy"
            # traefik -> Cilium Gateway API, servicelb -> Cilium BGP LB
            "--disable=traefik"
            "--disable=servicelb"
          ]
        else
          # Cilium reaches the API at 127.0.0.1:6443; agents have no apiserver
          # there, so move their load balancer (default 6444) to it.
          [ "--lb-server-port=6443" ];

      # Cilium's host firewall replaces it.
      networking.firewall.enable = lib.mkForce false;
      networking.nftables.enable = true;

      environment.systemPackages = with pkgs; [ bpftools ];
    };
}
