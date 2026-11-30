# cluster: prd (k8s-manifests)

Aspects whose `k8s-manifests` content reaches this scope, with the include
edges that brought them in. Hexagons are parametric aspects, trapezoids
are sub-aspects reached through `provides`, and loose nodes are the
policies that fired in each scope.

```mermaid
graph LR
  prd([prd]):::root

  subgraph ctx_cluster_prd["cluster: prd"]
  kubernetes__actions_runner_controller[/"kubernetes/actions-runner-controller"\]:::kubernetes__actions_runner_controller_c
  kubernetes__home_assistant__alertmanager[/"home-assistant/alertmanager"\]:::kubernetes__home_assistant__alertmanager_c
  kubernetes__media__animarr[/"media/animarr"\]:::kubernetes__media__animarr_c
  kubernetes__apiserver[/"kubernetes/apiserver"\]:::kubernetes__apiserver_c
  kubernetes__atuin[/"kubernetes/atuin"\]:::kubernetes__atuin_c
  kubernetes__cert_manager[/"kubernetes/cert-manager"\]:::kubernetes__cert_manager_c
  kubernetes__cilium[/"kubernetes/cilium"\]:::kubernetes__cilium_c
  kubernetes__cilium_bgp[/"kubernetes/cilium-bgp"\]:::kubernetes__cilium_bgp_c
  kubernetes__cilium_host_firewall[/"kubernetes/cilium-host-firewall"\]:::kubernetes__cilium_host_firewall_c
  kubernetes__cilium_network_policy[/"kubernetes/cilium-network-policy"\]:::kubernetes__cilium_network_policy_c
  kubernetes__cloudflared[/"kubernetes/cloudflared"\]:::kubernetes__cloudflared_c
  cluster["cluster"]:::cluster_c
  cluster_collect_firewall_ports["cluster-collect-firewall-ports"]:::cluster_collect_firewall_ports_c
  cluster_collect_k3s_nodes["cluster-collect-k3s-nodes"]:::cluster_collect_k3s_nodes_c
  cluster_to_nixidy["cluster-to-nixidy"]:::cluster_to_nixidy_c
  cluster_to_tofu["cluster-to-tofu"]:::cluster_to_tofu_c
  kubernetes__coredns[/"kubernetes/coredns"\]:::kubernetes__coredns_c
  kubernetes__envoy_gateway[/"kubernetes/envoy-gateway"\]:::kubernetes__envoy_gateway_c
  kubernetes__external_dns[/"kubernetes/external-dns"\]:::kubernetes__external_dns_c
  kubernetes__external_dns_cloudflare[/"kubernetes/external-dns-cloudflare"\]:::kubernetes__external_dns_cloudflare_c
  kubernetes__external_secrets[/"kubernetes/external-secrets"\]:::kubernetes__external_secrets_c
  kubernetes__flux[/"kubernetes/flux"\]:::kubernetes__flux_c
  kubernetes__flux_mcp[/"kubernetes/flux-mcp"\]:::kubernetes__flux_mcp_c
  kubernetes__flux_webhook[/"kubernetes/flux-webhook"\]:::kubernetes__flux_webhook_c
  kubernetes__home_assistant__frigate[/"home-assistant/frigate"\]:::kubernetes__home_assistant__frigate_c
  kubernetes__gateway_api_crds[/"kubernetes/gateway-api-crds"\]:::kubernetes__gateway_api_crds_c
  kubernetes__generic_device_plugin[/"kubernetes/generic-device-plugin"\]:::kubernetes__generic_device_plugin_c
  kubernetes__grafana_oidc[/"kubernetes/grafana-oidc"\]:::kubernetes__grafana_oidc_c
  kubernetes__grafana_operator[/"kubernetes/grafana-operator"\]:::kubernetes__grafana_operator_c
  kubernetes__home_assistant__home_assistant[/"home-assistant/home-assistant"\]:::kubernetes__home_assistant__home_assistant_c
  kubernetes__kanidm[/"kubernetes/kanidm"\]:::kubernetes__kanidm_c
  kubernetes__kopiur[/"kubernetes/kopiur"\]:::kubernetes__kopiur_c
  kubernetes__home_assistant__mosquitto[/"home-assistant/mosquitto"\]:::kubernetes__home_assistant__mosquitto_c
  cluster__nixidy__defaults[/"cluster/nixidy/defaults"\]:::cluster__nixidy__defaults_c
  kubernetes__opentelemetry_collector[/"kubernetes/opentelemetry-collector"\]:::kubernetes__opentelemetry_collector_c
  kubernetes__media__plex[/"media/plex"\]:::kubernetes__media__plex_c
  kubernetes__prometheus_operator_crds[/"kubernetes/prometheus-operator-crds"\]:::kubernetes__prometheus_operator_crds_c
  kubernetes__media__prowlarr[/"media/prowlarr"\]:::kubernetes__media__prowlarr_c
  kubernetes__media__radarr[/"media/radarr"\]:::kubernetes__media__radarr_c
  kubernetes__media__recyclarr[/"media/recyclarr"\]:::kubernetes__media__recyclarr_c
  kubernetes__renovate[/"kubernetes/renovate"\]:::kubernetes__renovate_c
  kubernetes__media__sabnzbd[/"media/sabnzbd"\]:::kubernetes__media__sabnzbd_c
  kubernetes__snapshot_controller[/"kubernetes/snapshot-controller"\]:::kubernetes__snapshot_controller_c
  kubernetes__media__sonarr[/"media/sonarr"\]:::kubernetes__media__sonarr_c
  kubernetes__trust_manager[/"kubernetes/trust-manager"\]:::kubernetes__trust_manager_c
  kubernetes__media__unpackerr[/"media/unpackerr"\]:::kubernetes__media__unpackerr_c
  kubernetes__victoria_metrics[/"kubernetes/victoria-metrics"\]:::kubernetes__victoria_metrics_c
  kubernetes__victoria_metrics_mcp[/"kubernetes/victoria-metrics-mcp"\]:::kubernetes__victoria_metrics_mcp_c
  kubernetes__zfs_localpv[/"kubernetes/zfs-localpv"\]:::kubernetes__zfs_localpv_c
  kubernetes__home_assistant__zigbee2mqtt[/"home-assistant/zigbee2mqtt"\]:::kubernetes__home_assistant__zigbee2mqtt_c
  cluster --> cluster__nixidy__defaults
  cluster --> prd
  prd --> kubernetes__actions_runner_controller
  prd --> kubernetes__home_assistant__alertmanager
  prd --> kubernetes__media__animarr
  prd --> kubernetes__apiserver
  prd --> kubernetes__atuin
  prd --> kubernetes__cert_manager
  prd --> kubernetes__cilium
  prd --> kubernetes__cilium_bgp
  prd --> kubernetes__cilium_host_firewall
  prd --> kubernetes__cilium_network_policy
  prd --> kubernetes__cloudflared
  prd --> kubernetes__coredns
  prd --> kubernetes__envoy_gateway
  prd --> kubernetes__external_dns
  prd --> kubernetes__external_dns_cloudflare
  prd --> kubernetes__external_secrets
  prd --> kubernetes__flux
  prd --> kubernetes__flux_mcp
  prd --> kubernetes__flux_webhook
  prd --> kubernetes__home_assistant__frigate
  prd --> kubernetes__gateway_api_crds
  prd --> kubernetes__generic_device_plugin
  prd --> kubernetes__grafana_oidc
  prd --> kubernetes__grafana_operator
  prd --> kubernetes__home_assistant__home_assistant
  prd --> kubernetes__kanidm
  prd --> kubernetes__kopiur
  prd --> kubernetes__home_assistant__mosquitto
  prd --> kubernetes__opentelemetry_collector
  prd --> kubernetes__media__plex
  prd --> kubernetes__prometheus_operator_crds
  prd --> kubernetes__media__prowlarr
  prd --> kubernetes__media__radarr
  prd --> kubernetes__media__recyclarr
  prd --> kubernetes__renovate
  prd --> kubernetes__media__sabnzbd
  prd --> kubernetes__snapshot_controller
  prd --> kubernetes__media__sonarr
  prd --> kubernetes__trust_manager
  prd --> kubernetes__media__unpackerr
  prd --> kubernetes__victoria_metrics
  prd --> kubernetes__victoria_metrics_mcp
  prd --> kubernetes__zfs_localpv
  prd --> kubernetes__home_assistant__zigbee2mqtt
  end


  classDef root fill:#218bff,stroke:#218bff,color:#1f2328,font-weight:bold
  classDef kubernetes__actions_runner_controller_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__home_assistant__alertmanager_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__media__animarr_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__apiserver_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__atuin_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__cert_manager_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__cilium_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__cilium_bgp_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__cilium_host_firewall_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__cilium_network_policy_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__cloudflared_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef cluster_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef cluster_collect_firewall_ports_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef cluster_collect_k3s_nodes_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef cluster_to_nixidy_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef cluster_to_tofu_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef kubernetes__coredns_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__envoy_gateway_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__external_dns_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__external_dns_cloudflare_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__external_secrets_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__flux_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__flux_mcp_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__flux_webhook_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__home_assistant__frigate_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__gateway_api_crds_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__generic_device_plugin_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__grafana_oidc_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__grafana_operator_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__home_assistant__home_assistant_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__kanidm_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__kopiur_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef kubernetes__home_assistant__mosquitto_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef cluster__nixidy__defaults_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px
  classDef kubernetes__opentelemetry_collector_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__media__plex_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef prd_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__prometheus_operator_crds_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__media__prowlarr_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__media__radarr_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__media__recyclarr_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__renovate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__media__sabnzbd_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__snapshot_controller_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__media__sonarr_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__trust_manager_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__media__unpackerr_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kubernetes__victoria_metrics_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef kubernetes__victoria_metrics_mcp_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__zfs_localpv_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kubernetes__home_assistant__zigbee2mqtt_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
style ctx_cluster_prd fill:#d0d7de,stroke:#8c959f,stroke-width:2px
```
