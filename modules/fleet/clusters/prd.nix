# prd k3s cluster instance, and the VLAN it runs on.
#
# The VLAN declaration lives here rather than in modules/inventory/networks.nix —
# proving den.networks entries are collectible from any entity, not just a
# flat registry, per that module's own original design intent. This is a
# plain Nix module-merge (den.networks.<name> can be set from any file), not
# a new resolve/policy mechanism.
#
# K3s reuses vlanId 40, previously named "Talos" and backing the legacy
# Talos+Flux cluster (clusters/dev/, out of scope here) that this cluster
# replaces. Renaming it is real, live RouterOS infrastructure — see
# generated/stacks/routeros/rb5009/main.tf.json after `write-flake`; requires a
# human-reviewed `just tofu routeros-rb5009 plan` before apply.
{ den, ... }:
let
  # Cilium's LoadBalancer IP pool, BGP-advertised to rb5009 — shared
  # between den.clusters.prd.networks.loadBalancer (read by
  # modules/aspects/kubernetes/cilium/bgp.nix) and the firewall forward-rule
  # below, so the two can't drift apart.
  lbCidr = "10.0.42.0/24";
in
{
  den.networks.K3s = {
    vlanId = 40;
    domain = "k3s.home.kidibox.net";
    internetAccess = true;
  };

  den.clusters.prd = {
    system-access-groups = [
      "admins"
      "home"
    ];
    network = "K3s";
    domain = "kidibox.net";

    secrets.onepasswordVault = "home-ops-prd";

    # One bare-metal server (k3s-prd-0) and no agents.
    k3s.datastore = "sqlite";

    cloudflare = {
      accountId = "fadfc390b1e5fb0ce019b9f7a8917d42";
      zoneId = "dba2b63221015f1957d718defbf6b871";
      tunnelId = "35161cfa-48b9-45eb-ac15-0574ec58fb7f";
    };

    networks = {
      pods = {
        cidr = "172.40.0.0/16";
        description = "k3s pod overlay network";
      };
      services = {
        cidr = "172.42.0.0/16";
        description = "k3s service overlay network";
        assignments = {
          coredns = "172.42.0.10";
          # VLSingle, for the k3s nodes' journals (logs.nix): the hosts
          # don't resolve cluster DNS. Not .11: the removed journal-upload
          # Service holds it until Flux prunes it, after applying this one.
          vlsingle-hosts = "172.42.0.12";
        };
      };
      loadBalancer = {
        cidr = lbCidr;
        description = "Cilium BGP-advertised LoadBalancer IP pool";
        # Pinned so a rebuilt cluster hands out the same addresses (DNS records,
        # kubeconfigs and the k3s servers' /etc/hosts entry point at them).
        # Anything else in the pool is allocated dynamically.
        assignments = {
          kube-api = "10.0.42.1";
          apps-gateway = "10.0.42.2";
          # The syslog gateway (opentelemetry-collector/syslog.nix): the
          # RouterOS devices and CoreELEC are configured with it.
          syslog = "10.0.42.3";
          # The other hosts' journals, through an insert-only VMAuth
          # (victoria-metrics/hosts.nix).
          logs = "10.0.42.4";
        };
      };
    };

    bgp = {
      localAsn = 64513;
      peers = [
        {
          name = "rb5009";
          ip = "10.0.40.1";
          asn = 64512;
        }
      ];
    };

    # OpenEBS LocalPV-ZFS on k3s-prd-0's zroot/k8s.
    storage = {
      replicatedClass = "zfs";
      localClass = "zfs";
    };

    # Full on-site backups next to r2's, and the claims restore from them:
    # the cluster moved from the Incus VMs onto k3s-prd-0 by restoring every
    # claim from its last `-full` snapshot. Rebuilding without k3s-prd-0's
    # disks means restoreFrom = "r2" (and kopiur.backups = false until the
    # restored apps are verified).
    kopiur.local = true;
    kopiur.restoreFrom = "local";

    nixidy = {
      repository = "https://github.com/kid/home-ops.git";
      branch = "main";
      rootPath = "generated/manifests/prd";
    };
  };

  # cert-manager provides the cluster CA (Hubble mTLS, backend TLS) and the
  # wildcard cert (modules/aspects/kubernetes/cert-manager/default.nix) — Helm's own cert
  # generation isn't idempotent across renders. external-secrets provides
  # Kubernetes secrets (modules/aspects/kubernetes/external-secrets/default.nix).
  den.aspects.prd.includes = with den.aspects.kubernetes; [
    gateway-api-crds
    cilium
    cilium-bgp
    cilium-host-firewall
    cilium-network-policy
    envoy-gateway
    cert-manager
    trust-manager
    coredns
    flux
    flux-mcp
    flux-webhook
    apiserver
    snapshot-controller
    generic-device-plugin
    zfs-localpv
    external-dns
    external-secrets
    kopiur
    kanidm
    prometheus-operator-crds
    victoria-metrics
    victoria-metrics-mcp
    victoria-metrics-hosts
    opentelemetry-collector
    opentelemetry-collector-syslog
    mktxp
    grafana-operator
    grafana-oidc
    cloudflared
    external-dns-cloudflare
    home-assistant.home-assistant
    home-assistant.mosquitto
    home-assistant.zigbee2mqtt
    home-assistant.frigate
    home-assistant.alertmanager
    media.prowlarr
    media.animarr
    media.sonarr
    media.radarr
    media.sabnzbd
    media.plex
    media.unpackerr
    media.recyclarr
    actions-runner-controller
    renovate
    atuin
  ];

  # Rules with no single-app owner: the LB CIDR rule is cluster-wide.
  den.aspects.prd.firewall = { cluster, ... }: [
    {
      inherit (cluster) network;
      forward = [
        {
          action = "accept";
          dst_address = lbCidr;
          comment = "Allow Traffic to load balancer ips";
        }
      ];
    }
  ];
}
