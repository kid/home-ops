# Flux apps

## Cluster prd

Every app's Flux Kustomization in prd, in a box per
namespace. An arrow from A to B means B's `flux.dependsOn` lists A:
Flux applies B only once A is Ready. Apps without arrows reconcile
independently.

```mermaid
graph LR
subgraph ns_agent_canvas["agent-canvas"]
  k_agent_canvas["agent-canvas"]
end
subgraph ns_arc_runners["arc-runners"]
  k_actions_runners["actions-runners"]
end
subgraph ns_arc_system["arc-system"]
  k_actions_runner_controller["actions-runner-controller"]
end
subgraph ns_atuin["atuin"]
  k_atuin["atuin"]
end
subgraph ns_cert_manager["cert-manager"]
  k_cert_manager["cert-manager"]
  k_cert_manager_config["cert-manager-config"]
  k_trust_manager["trust-manager"]
  k_trust_manager_config["trust-manager-config"]
end
subgraph ns_cloudflare_tunnel_system["cloudflare-tunnel-system"]
  k_cloudflare_tunnel_gateway["cloudflare-tunnel-gateway"]
end
subgraph ns_crowdsec["crowdsec"]
  k_crowdsec["crowdsec"]
end
subgraph ns_default["default"]
  k_apiserver["apiserver"]
end
subgraph ns_dns["dns"]
  k_knot_resolver["knot-resolver"]
end
subgraph ns_envoy_gateway_system["envoy-gateway-system"]
  k_envoy_gateway["envoy-gateway"]
end
subgraph ns_external_dns["external-dns"]
  k_external_dns["external-dns"]
  k_external_dns_cloudflare["external-dns-cloudflare"]
end
subgraph ns_external_secrets["external-secrets"]
  k_external_secrets["external-secrets"]
  k_external_secrets_config["external-secrets-config"]
end
subgraph ns_falco["falco"]
  k_falco["falco"]
end
subgraph ns_flux_system["flux-system"]
  k_flux_operator["flux-operator"]
  k_flux_operator_mcp["flux-operator-mcp"]
  k_flux_web["flux-web"]
  k_flux_web_client["flux-web-client"]
  k_flux_webhook["flux-webhook"]
end
subgraph ns_home_assistant["home-assistant"]
  k_frigate["frigate"]
  k_home_assistant["home-assistant"]
  k_mosquitto["mosquitto"]
  k_zigbee2mqtt["zigbee2mqtt"]
end
subgraph ns_kanidm["kanidm"]
  k_kanidm["kanidm"]
  k_kaniop["kaniop"]
end
subgraph ns_kopiur_system["kopiur-system"]
  k_kopiur["kopiur"]
  k_kopiur_config["kopiur-config"]
end
subgraph ns_kube_system["kube-system"]
  k_cilium["cilium"]
  k_coredns["coredns"]
  k_generic_device_plugin["generic-device-plugin"]
end
subgraph ns_media["media"]
  k_animarr["animarr"]
  k_exportarr["exportarr"]
  k_plex["plex"]
  k_prowlarr["prowlarr"]
  k_radarr["radarr"]
  k_radarr_fr["radarr-fr"]
  k_recyclarr["recyclarr"]
  k_sabnzbd["sabnzbd"]
  k_sonarr["sonarr"]
  k_sonarr_fr["sonarr-fr"]
  k_unpackerr["unpackerr"]
end
subgraph ns_monitoring["monitoring"]
  k_grafana_operator["grafana-operator"]
  k_kube_state_metrics["kube-state-metrics"]
  k_mktxp["mktxp"]
  k_node_exporter["node-exporter"]
  k_opentelemetry_collector["opentelemetry-collector"]
  k_opentelemetry_collector_syslog["opentelemetry-collector-syslog"]
  k_prometheus_operator_crds["prometheus-operator-crds"]
  k_victoria_logs["victoria-logs"]
  k_victoria_metrics["victoria-metrics"]
  k_victoria_metrics_operator["victoria-metrics-operator"]
end
subgraph ns_renovate["renovate"]
  k_renovate["renovate"]
end
subgraph ns_snapshot_controller["snapshot-controller"]
  k_snapshot_controller["snapshot-controller"]
end
subgraph ns_zfs_localpv["zfs-localpv"]
  k_zfs_localpv["zfs-localpv"]
end
k_victoria_metrics --> k_actions_runner_controller
k_grafana_operator --> k_actions_runner_controller
k_external_secrets_config --> k_actions_runners
k_actions_runner_controller --> k_actions_runners
k_kaniop --> k_agent_canvas
k_kopiur_config --> k_agent_canvas
k_kaniop --> k_animarr
k_kopiur_config --> k_animarr
k_external_secrets_config --> k_animarr
k_kaniop --> k_apiserver
k_kopiur_config --> k_atuin
k_cert_manager --> k_cert_manager_config
k_external_secrets_config --> k_cert_manager_config
k_kaniop --> k_cilium
k_cert_manager --> k_cilium
k_external_secrets_config --> k_cloudflare_tunnel_gateway
k_external_secrets_config --> k_crowdsec
k_grafana_operator --> k_crowdsec
k_cert_manager --> k_envoy_gateway
k_external_secrets --> k_envoy_gateway
k_victoria_metrics --> k_exportarr
k_grafana_operator --> k_exportarr
k_external_secrets_config --> k_external_dns
k_external_secrets_config --> k_external_dns_cloudflare
k_external_secrets --> k_external_secrets_config
k_grafana_operator --> k_falco
k_flux_web_client --> k_flux_web
k_kaniop --> k_flux_web_client
k_flux_operator --> k_flux_webhook
k_external_secrets_config --> k_flux_webhook
k_kaniop --> k_frigate
k_kopiur_config --> k_frigate
k_mosquitto --> k_frigate
k_external_secrets_config --> k_frigate
k_kaniop --> k_grafana_operator
k_kopiur_config --> k_grafana_operator
k_kopiur_config --> k_home_assistant
k_cilium --> k_home_assistant
k_external_secrets_config --> k_home_assistant
k_kaniop --> k_kanidm
k_kopiur_config --> k_kanidm
k_cert_manager --> k_kanidm
k_cert_manager --> k_kaniop
k_victoria_metrics --> k_knot_resolver
k_grafana_operator --> k_knot_resolver
k_kopiur --> k_kopiur_config
k_external_secrets_config --> k_kopiur_config
k_victoria_metrics_operator --> k_kube_state_metrics
k_external_secrets_config --> k_mktxp
k_victoria_metrics --> k_mktxp
k_grafana_operator --> k_mktxp
k_cert_manager --> k_mosquitto
k_external_secrets_config --> k_mosquitto
k_victoria_metrics_operator --> k_node_exporter
k_kopiur_config --> k_plex
k_kaniop --> k_prowlarr
k_kopiur_config --> k_prowlarr
k_external_secrets_config --> k_prowlarr
k_kaniop --> k_radarr
k_kopiur_config --> k_radarr
k_external_secrets_config --> k_radarr
k_kaniop --> k_radarr_fr
k_kopiur_config --> k_radarr_fr
k_external_secrets_config --> k_radarr_fr
k_kaniop --> k_recyclarr
k_animarr --> k_recyclarr
k_radarr --> k_recyclarr
k_radarr_fr --> k_recyclarr
k_sonarr --> k_recyclarr
k_sonarr_fr --> k_recyclarr
k_kaniop --> k_renovate
k_external_secrets_config --> k_renovate
k_kaniop --> k_sabnzbd
k_kopiur_config --> k_sabnzbd
k_external_secrets_config --> k_sabnzbd
k_kaniop --> k_sonarr
k_kopiur_config --> k_sonarr
k_external_secrets_config --> k_sonarr
k_kaniop --> k_sonarr_fr
k_kopiur_config --> k_sonarr_fr
k_external_secrets_config --> k_sonarr_fr
k_cert_manager --> k_trust_manager
k_trust_manager --> k_trust_manager_config
k_radarr --> k_unpackerr
k_radarr_fr --> k_unpackerr
k_sonarr --> k_unpackerr
k_animarr --> k_unpackerr
k_sonarr_fr --> k_unpackerr
k_kaniop --> k_victoria_logs
k_kopiur_config --> k_victoria_logs
k_victoria_metrics_operator --> k_victoria_logs
k_kaniop --> k_victoria_metrics
k_kopiur_config --> k_victoria_metrics
k_external_secrets_config --> k_victoria_metrics
k_victoria_metrics_operator --> k_victoria_metrics
k_cert_manager --> k_victoria_metrics_operator
k_kaniop --> k_zigbee2mqtt
k_kopiur_config --> k_zigbee2mqtt
k_mosquitto --> k_zigbee2mqtt
style k_actions_runner_controller fill:#bf8700,stroke:#bf8700,color:#1f2328
style k_actions_runners fill:#e16f24,stroke:#e16f24,color:#1f2328
style k_agent_canvas fill:#fa4549,stroke:#fa4549,color:#1f2328
style k_animarr fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_apiserver fill:#e85aad,stroke:#e85aad,color:#1f2328
style k_atuin fill:#2da44e,stroke:#2da44e,color:#1f2328
style k_cert_manager fill:#339D9B,stroke:#339D9B,color:#1f2328
style k_cert_manager_config fill:#339D9B,stroke:#339D9B,color:#1f2328
style k_cilium fill:#eaeef2,stroke:#e16f24,stroke-width:2px,color:#e16f24,stroke-dasharray:5 3
style k_cloudflare_tunnel_gateway fill:#218bff,stroke:#218bff,color:#1f2328
style k_coredns fill:#eaeef2,stroke:#e16f24,stroke-width:2px,color:#e16f24,stroke-dasharray:5 3
style k_crowdsec fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_envoy_gateway fill:#eaeef2,stroke:#e16f24,stroke-width:2px,color:#e16f24
style k_exportarr fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_external_dns fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700
style k_external_dns_cloudflare fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700
style k_external_secrets fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e
style k_external_secrets_config fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e
style k_falco fill:#eaeef2,stroke:#339D9B,stroke-width:2px,color:#339D9B
style k_flux_operator fill:#eaeef2,stroke:#218bff,stroke-width:2px,color:#218bff
style k_flux_operator_mcp fill:#eaeef2,stroke:#218bff,stroke-width:2px,color:#218bff
style k_flux_web fill:#eaeef2,stroke:#218bff,stroke-width:2px,color:#218bff
style k_flux_web_client fill:#eaeef2,stroke:#218bff,stroke-width:2px,color:#218bff
style k_flux_webhook fill:#eaeef2,stroke:#218bff,stroke-width:2px,color:#218bff
style k_frigate fill:#eaeef2,stroke:#a475f9,stroke-width:2px,color:#a475f9
style k_generic_device_plugin fill:#eaeef2,stroke:#e16f24,stroke-width:2px,color:#e16f24,stroke-dasharray:5 3
style k_grafana_operator fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_home_assistant fill:#eaeef2,stroke:#a475f9,stroke-width:2px,color:#a475f9
style k_kanidm fill:#eaeef2,stroke:#e85aad,stroke-width:2px,color:#e85aad
style k_kaniop fill:#eaeef2,stroke:#e85aad,stroke-width:2px,color:#e85aad
style k_knot_resolver fill:#eaeef2,stroke:#fa4549,stroke-width:2px,color:#fa4549
style k_kopiur fill:#eaeef2,stroke:#fa4549,stroke-width:2px,color:#fa4549,stroke-dasharray:5 3
style k_kopiur_config fill:#eaeef2,stroke:#fa4549,stroke-width:2px,color:#fa4549,stroke-dasharray:5 3
style k_kube_state_metrics fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_mktxp fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_mosquitto fill:#eaeef2,stroke:#a475f9,stroke-width:2px,color:#a475f9
style k_node_exporter fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_opentelemetry_collector fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_opentelemetry_collector_syslog fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_plex fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_prometheus_operator_crds fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_prowlarr fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_radarr fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_radarr_fr fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_recyclarr fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_renovate fill:#eaeef2,stroke:#339D9B,stroke-width:2px,color:#339D9B,stroke-dasharray:5 3
style k_sabnzbd fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_snapshot_controller fill:#eaeef2,stroke:#218bff,stroke-width:2px,color:#218bff,stroke-dasharray:5 3
style k_sonarr fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_sonarr_fr fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_trust_manager fill:#339D9B,stroke:#339D9B,color:#1f2328
style k_trust_manager_config fill:#339D9B,stroke:#339D9B,color:#1f2328
style k_unpackerr fill:#eaeef2,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style k_victoria_logs fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_victoria_metrics fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_victoria_metrics_operator fill:#eaeef2,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style k_zfs_localpv fill:#eaeef2,stroke:#a475f9,stroke-width:2px,color:#a475f9,stroke-dasharray:5 3
style k_zigbee2mqtt fill:#eaeef2,stroke:#a475f9,stroke-width:2px,color:#a475f9
style ns_agent_canvas fill:#d0d7de,stroke:#fa4549,stroke-width:2px,color:#fa4549
style ns_arc_runners fill:#d0d7de,stroke:#e16f24,stroke-width:2px,color:#e16f24
style ns_arc_system fill:#d0d7de,stroke:#bf8700,stroke-width:2px,color:#bf8700
style ns_atuin fill:#d0d7de,stroke:#2da44e,stroke-width:2px,color:#2da44e
style ns_cert_manager fill:#d0d7de,stroke:#339D9B,stroke-width:2px,color:#339D9B
style ns_cloudflare_tunnel_system fill:#d0d7de,stroke:#218bff,stroke-width:2px,color:#218bff
style ns_crowdsec fill:#d0d7de,stroke:#a475f9,stroke-width:2px,color:#a475f9
style ns_default fill:#d0d7de,stroke:#e85aad,stroke-width:2px,color:#e85aad
style ns_dns fill:#d0d7de,stroke:#fa4549,stroke-width:2px,color:#fa4549
style ns_envoy_gateway_system fill:#d0d7de,stroke:#e16f24,stroke-width:2px,color:#e16f24
style ns_external_dns fill:#d0d7de,stroke:#bf8700,stroke-width:2px,color:#bf8700
style ns_external_secrets fill:#d0d7de,stroke:#2da44e,stroke-width:2px,color:#2da44e
style ns_falco fill:#d0d7de,stroke:#339D9B,stroke-width:2px,color:#339D9B
style ns_flux_system fill:#d0d7de,stroke:#218bff,stroke-width:2px,color:#218bff
style ns_home_assistant fill:#d0d7de,stroke:#a475f9,stroke-width:2px,color:#a475f9
style ns_kanidm fill:#d0d7de,stroke:#e85aad,stroke-width:2px,color:#e85aad
style ns_kopiur_system fill:#d0d7de,stroke:#fa4549,stroke-width:2px,color:#fa4549,stroke-dasharray:5 3
style ns_kube_system fill:#d0d7de,stroke:#e16f24,stroke-width:2px,color:#e16f24,stroke-dasharray:5 3
style ns_media fill:#d0d7de,stroke:#bf8700,stroke-width:2px,color:#bf8700,stroke-dasharray:5 3
style ns_monitoring fill:#d0d7de,stroke:#2da44e,stroke-width:2px,color:#2da44e,stroke-dasharray:5 3
style ns_renovate fill:#d0d7de,stroke:#339D9B,stroke-width:2px,color:#339D9B,stroke-dasharray:5 3
style ns_snapshot_controller fill:#d0d7de,stroke:#218bff,stroke-width:2px,color:#218bff,stroke-dasharray:5 3
style ns_zfs_localpv fill:#d0d7de,stroke:#a475f9,stroke-width:2px,color:#a475f9,stroke-dasharray:5 3
```
