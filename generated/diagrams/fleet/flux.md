# Flux apps

## Cluster prd

Every app's Flux Kustomization in prd, with its
namespace, coloured by namespace (more namespaces than colours, so
colours repeat). An arrow from A to B means B's `flux.dependsOn`
lists A: Flux applies B only once A is Ready, so apps further right
wait on those to their left. Apps without arrows reconcile
independently.

```mermaid
graph LR
k_actions_runner_controller["actions-runner-controller<br/>arc-system"]
k_actions_runners["actions-runners<br/>arc-runners"]
k_animarr["animarr<br/>media"]
k_apiserver["apiserver<br/>default"]
k_atuin["atuin<br/>atuin"]
k_cert_manager["cert-manager<br/>cert-manager"]
k_cert_manager_config["cert-manager-config<br/>cert-manager"]
k_cilium["cilium<br/>kube-system"]
k_cloudflare_tunnel_gateway["cloudflare-tunnel-gateway<br/>cloudflare-tunnel-system"]
k_coredns["coredns<br/>kube-system"]
k_envoy_gateway["envoy-gateway<br/>envoy-gateway-system"]
k_external_dns["external-dns<br/>external-dns"]
k_external_dns_cloudflare["external-dns-cloudflare<br/>external-dns"]
k_external_secrets["external-secrets<br/>external-secrets"]
k_external_secrets_config["external-secrets-config<br/>external-secrets"]
k_flux_operator["flux-operator<br/>flux-system"]
k_flux_operator_mcp["flux-operator-mcp<br/>flux-system"]
k_flux_web["flux-web<br/>flux-system"]
k_flux_web_client["flux-web-client<br/>flux-system"]
k_flux_webhook["flux-webhook<br/>flux-system"]
k_frigate["frigate<br/>home-assistant"]
k_generic_device_plugin["generic-device-plugin<br/>kube-system"]
k_grafana_operator["grafana-operator<br/>monitoring"]
k_home_assistant["home-assistant<br/>home-assistant"]
k_kanidm["kanidm<br/>kanidm"]
k_kaniop["kaniop<br/>kanidm"]
k_kopiur["kopiur<br/>kopiur-system"]
k_kopiur_config["kopiur-config<br/>kopiur-system"]
k_mosquitto["mosquitto<br/>home-assistant"]
k_opentelemetry_collector["opentelemetry-collector<br/>monitoring"]
k_plex["plex<br/>media"]
k_prometheus_operator_crds["prometheus-operator-crds<br/>monitoring"]
k_prowlarr["prowlarr<br/>media"]
k_radarr["radarr<br/>media"]
k_recyclarr["recyclarr<br/>media"]
k_renovate["renovate<br/>renovate"]
k_sabnzbd["sabnzbd<br/>media"]
k_snapshot_controller["snapshot-controller<br/>snapshot-controller"]
k_sonarr["sonarr<br/>media"]
k_trust_manager["trust-manager<br/>cert-manager"]
k_trust_manager_config["trust-manager-config<br/>cert-manager"]
k_unpackerr["unpackerr<br/>media"]
k_victoria_metrics["victoria-metrics<br/>monitoring"]
k_zfs_localpv["zfs-localpv<br/>zfs-localpv"]
k_zigbee2mqtt["zigbee2mqtt<br/>home-assistant"]
k_external_secrets_config --> k_actions_runners
k_actions_runner_controller --> k_actions_runners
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
k_cert_manager --> k_envoy_gateway
k_external_secrets --> k_envoy_gateway
k_external_secrets_config --> k_external_dns
k_external_secrets_config --> k_external_dns_cloudflare
k_external_secrets --> k_external_secrets_config
k_flux_web_client --> k_flux_web
k_kaniop --> k_flux_web_client
k_flux_operator --> k_flux_webhook
k_external_secrets_config --> k_flux_webhook
k_kaniop --> k_frigate
k_kopiur_config --> k_frigate
k_mosquitto --> k_frigate
k_external_secrets_config --> k_frigate
k_kopiur_config --> k_grafana_operator
k_kaniop --> k_grafana_operator
k_kopiur_config --> k_home_assistant
k_cilium --> k_home_assistant
k_external_secrets_config --> k_home_assistant
k_kaniop --> k_kanidm
k_kopiur_config --> k_kanidm
k_cert_manager --> k_kanidm
k_cert_manager --> k_kaniop
k_kopiur --> k_kopiur_config
k_external_secrets_config --> k_kopiur_config
k_cert_manager --> k_mosquitto
k_external_secrets_config --> k_mosquitto
k_kopiur_config --> k_plex
k_kaniop --> k_prowlarr
k_kopiur_config --> k_prowlarr
k_external_secrets_config --> k_prowlarr
k_kaniop --> k_radarr
k_kopiur_config --> k_radarr
k_external_secrets_config --> k_radarr
k_animarr --> k_recyclarr
k_radarr --> k_recyclarr
k_sonarr --> k_recyclarr
k_kaniop --> k_renovate
k_external_secrets_config --> k_renovate
k_kaniop --> k_sabnzbd
k_kopiur_config --> k_sabnzbd
k_external_secrets_config --> k_sabnzbd
k_kaniop --> k_sonarr
k_kopiur_config --> k_sonarr
k_external_secrets_config --> k_sonarr
k_cert_manager --> k_trust_manager
k_trust_manager --> k_trust_manager_config
k_radarr --> k_unpackerr
k_sonarr --> k_unpackerr
k_animarr --> k_unpackerr
k_kaniop --> k_victoria_metrics
k_cert_manager --> k_victoria_metrics
k_external_secrets_config --> k_victoria_metrics
k_kopiur_config --> k_victoria_metrics
k_kaniop --> k_zigbee2mqtt
k_kopiur_config --> k_zigbee2mqtt
k_mosquitto --> k_zigbee2mqtt
style k_actions_runner_controller fill:#e16f24,stroke:#e16f24,color:#1f2328
style k_actions_runners fill:#fa4549,stroke:#fa4549,color:#1f2328
style k_animarr fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_apiserver fill:#218bff,stroke:#218bff,color:#1f2328
style k_atuin fill:#bf8700,stroke:#bf8700,color:#1f2328
style k_cert_manager fill:#2da44e,stroke:#2da44e,color:#1f2328
style k_cert_manager_config fill:#2da44e,stroke:#2da44e,color:#1f2328
style k_cilium fill:#218bff,stroke:#218bff,color:#1f2328
style k_cloudflare_tunnel_gateway fill:#339D9B,stroke:#339D9B,color:#1f2328
style k_coredns fill:#218bff,stroke:#218bff,color:#1f2328
style k_envoy_gateway fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_external_dns fill:#e85aad,stroke:#e85aad,color:#1f2328
style k_external_dns_cloudflare fill:#e85aad,stroke:#e85aad,color:#1f2328
style k_external_secrets fill:#fa4549,stroke:#fa4549,color:#1f2328
style k_external_secrets_config fill:#fa4549,stroke:#fa4549,color:#1f2328
style k_flux_operator fill:#e16f24,stroke:#e16f24,color:#1f2328
style k_flux_operator_mcp fill:#e16f24,stroke:#e16f24,color:#1f2328
style k_flux_web fill:#e16f24,stroke:#e16f24,color:#1f2328
style k_flux_web_client fill:#e16f24,stroke:#e16f24,color:#1f2328
style k_flux_webhook fill:#e16f24,stroke:#e16f24,color:#1f2328
style k_frigate fill:#bf8700,stroke:#bf8700,color:#1f2328
style k_generic_device_plugin fill:#218bff,stroke:#218bff,color:#1f2328
style k_grafana_operator fill:#e85aad,stroke:#e85aad,color:#1f2328
style k_home_assistant fill:#bf8700,stroke:#bf8700,color:#1f2328
style k_kanidm fill:#2da44e,stroke:#2da44e,color:#1f2328
style k_kaniop fill:#2da44e,stroke:#2da44e,color:#1f2328
style k_kopiur fill:#339D9B,stroke:#339D9B,color:#1f2328
style k_kopiur_config fill:#339D9B,stroke:#339D9B,color:#1f2328
style k_mosquitto fill:#bf8700,stroke:#bf8700,color:#1f2328
style k_opentelemetry_collector fill:#e85aad,stroke:#e85aad,color:#1f2328
style k_plex fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_prometheus_operator_crds fill:#e85aad,stroke:#e85aad,color:#1f2328
style k_prowlarr fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_radarr fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_recyclarr fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_renovate fill:#fa4549,stroke:#fa4549,color:#1f2328
style k_sabnzbd fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_snapshot_controller fill:#e16f24,stroke:#e16f24,color:#1f2328
style k_sonarr fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_trust_manager fill:#2da44e,stroke:#2da44e,color:#1f2328
style k_trust_manager_config fill:#2da44e,stroke:#2da44e,color:#1f2328
style k_unpackerr fill:#a475f9,stroke:#a475f9,color:#1f2328
style k_victoria_metrics fill:#e85aad,stroke:#e85aad,color:#1f2328
style k_zfs_localpv fill:#bf8700,stroke:#bf8700,color:#1f2328
style k_zigbee2mqtt fill:#bf8700,stroke:#bf8700,color:#1f2328
```
