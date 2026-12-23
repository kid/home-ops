# prd k3s cluster instance, and the VLAN it runs on.
{ den, ... }:
let
  # Shared by the BGP config and the firewall rule below.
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

    k3s.datastore = "sqlite";

    # Its BGP resources are on rb5009.
    tofu.dependsOn = [ "routeros-rb5009" ];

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
          # The hosts don't resolve cluster DNS.
          vlsingle-hosts = "172.42.0.12";
        };
      };
      loadBalancer = {
        cidr = lbCidr;
        description = "Cilium BGP-advertised LoadBalancer IP pool";
        # Pinned so a rebuilt cluster hands out the same addresses.
        assignments = {
          kube-api = "10.0.42.1";
          apps-gateway = "10.0.42.2";
          syslog = "10.0.42.3";
          logs = "10.0.42.4";
          knot-resolver = "10.0.42.5";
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

    storage = {
      replicatedClass = "zfs";
      localClass = "zfs";
    };

    # Rebuilding without k3s-prd-0's disks needs restoreFrom = "r2".
    kopiur.local = true;
    kopiur.restoreFrom = "local";

    nixidy = {
      repository = "https://github.com/kid/home-ops.git";
      branch = "main";
      rootPath = "generated/manifests/prd";
    };
  };

  # cert-manager issues the certs: Helm's own cert generation isn't idempotent across renders.
  den.aspects.prd.includes = with den.aspects.kubernetes; [
    envoy-gateway.gateway-api-crds
    cilium
    cilium.bgp
    cilium.host-firewall
    cilium.network-policy
    envoy-gateway
    cert-manager
    trust-manager
    coredns
    flux
    flux.mcp
    flux.webhook
    apiserver
    apiserver.audit
    snapshot-controller
    generic-device-plugin
    zfs-localpv
    external-dns
    external-secrets
    kopiur
    kanidm
    prometheus-operator-crds
    victoria-metrics
    victoria-metrics.mcp
    victoria-metrics.host-audit
    victoria-metrics.hosts
    victoria-metrics.logs
    victoria-metrics.auth
    opentelemetry-collector
    opentelemetry-collector.syslog
    mktxp
    grafana-operator
    grafana-operator.oidc
    cloudflared
    cloudflared.waf
    crowdsec
    falco
    external-dns-cloudflare
    home-assistant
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
    media.exportarr
    actions-runner-controller
    renovate
    atuin
    knot-resolver
  ];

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
