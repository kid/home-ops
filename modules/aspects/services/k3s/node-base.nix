# Kernel, tooling and kubelet settings every k3s node needs.
{ den, ... }:
{
  den.aspects.services.k3s.node-base.includes = [
    den.aspects.services.k3s.cordon-on-shutdown
    den.aspects.system.logs
    den.aspects.services.k3s.disk-power-mode
  ];

  # An agent losing /etc/rancher/node/password is refused when it rejoins.
  den.aspects.services.k3s.node-base.persist.directories = [
    "/etc/rancher"
    "/var/lib/kubelet"
    "/var/lib/rancher"
  ];

  den.aspects.services.k3s.node-base.nixos =
    { pkgs, ... }:
    let
      shutdownGracePeriod = 180;
    in
    {
      # The release the clusters run: k3s doesn't support downgrades.
      services.k3s.package = pkgs.k3s_1_37;

      # Lets apps close their SQLite databases and NFS mounts before the network goes down.
      services.k3s.gracefulNodeShutdown = {
        enable = true;
        shutdownGracePeriod = "${toString shutdownGracePeriod}s";
        shutdownGracePeriodCriticalPods = "60s";
      };
      # The kubelet holds its delay through a logind inhibitor lock, which
      # logind caps at this (5s by default).
      services.logind.settings.Login.InhibitDelayMaxSec = shutdownGracePeriod;

      # On cgroup v2 the kubelet otherwise sets memory.oom.group, so one
      # child exceeding the limit (e.g. a Plex Transcoder) kills the whole container.
      services.k3s.extraKubeletConfig.singleProcessOOMKill = true;

      boot.kernelModules = [
        "br_netfilter"
        "overlay"
        "ip_vs"
        "ip_vs_rr"
        "ip_vs_wrr"
        "ip_vs_sh"
      ];
      boot.kernel.sysctl = {
        "net.bridge.bridge-nf-call-iptables" = 1;
        "net.bridge.bridge-nf-call-ip6tables" = 1;
        "net.core.bpf_jit_enable" = 1;
        "net.core.bpf_jit_harden" = 0;
      };

      boot.supportedFilesystems = [ "nfs" ];

      environment.systemPackages = [
        pkgs.iptables
        pkgs.nftables
      ];
    };
}
