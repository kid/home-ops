# Pipe flow

## Pipes

Which aspects feed which scopes through `pipe.collect`
(`modules/den/policies/pipes.nix`, `firewall-ports.nix`). Each
box is a scope, holding the aspects in it that emit into a pipe;
each circle is a pipe, and its arrows out go to the scopes that
collect it. A scope that both emits and collects a pipe (e.g.
k3s-prd-0 and `k3s-nodes`) only receives the other emitters'
values. Collect predicates and filters are not evaluated, so an
arrow means the pipe reaches the scope, not that a value survives
the filter.

```mermaid
graph LR
p_firewall_ports(("firewall-ports"))
p_k3s_nodes(("k3s-nodes"))
p_app_datasets(("app-datasets"))
p_firewall(("firewall"))
subgraph s_cluster_prd__fleet_fleet["cluster: prd"]
  a_cluster_prd__fleet_fleet__prd["prd"]
  a_cluster_prd__fleet_fleet__kubernetes_cilium["kubernetes/cilium"]
  a_cluster_prd__fleet_fleet__kubernetes_cilium_bgp["kubernetes/cilium-bgp"]
  a_cluster_prd__fleet_fleet__kubernetes_external_dns["kubernetes/external-dns"]
  a_cluster_prd__fleet_fleet__kubernetes_kopiur["kubernetes/kopiur"]
  a_cluster_prd__fleet_fleet__kubernetes_victoria_metrics["kubernetes/victoria-metrics"]
  a_cluster_prd__fleet_fleet__kubernetes_opentelemetry_collector_syslog["kubernetes/opentelemetry-collector-syslog"]
  a_cluster_prd__fleet_fleet__kubernetes_mktxp["kubernetes/mktxp"]
  a_cluster_prd__fleet_fleet__kubernetes_home_assistant_home_assistant["kubernetes/home-assistant/home-assistant"]
  a_cluster_prd__fleet_fleet__kubernetes_home_assistant_zigbee2mqtt["kubernetes/home-assistant/zigbee2mqtt"]
  a_cluster_prd__fleet_fleet__kubernetes_home_assistant_frigate["kubernetes/home-assistant/frigate"]
  a_cluster_prd__fleet_fleet__kubernetes_media_plex["kubernetes/media/plex"]
end
subgraph s_fleet_fleet__host_k3s_prd_0["host: k3s-prd-0"]
  a_fleet_fleet__host_k3s_prd_0__k3s_prd_0["k3s-prd-0"]
  a_fleet_fleet__host_k3s_prd_0__k3s_server["k3s/server"]
end
subgraph s_fleet_fleet__host_test_vm["host: test-vm"]
  a_fleet_fleet__host_test_vm__k3s_server["k3s/server"]
end
subgraph s_fleet_fleet__network_Guest["network: Guest"]
  a_fleet_fleet__network_Guest__routeros_internet_access["routeros/internet-access"]
end
subgraph s_fleet_fleet__network_IotInternet["network: IotInternet"]
  a_fleet_fleet__network_IotInternet__routeros_internet_access["routeros/internet-access"]
end
subgraph s_fleet_fleet__network_IotLocal["network: IotLocal"]
  a_fleet_fleet__network_IotLocal__routeros_internet_access["routeros/internet-access"]
end
subgraph s_fleet_fleet__network_K3s["network: K3s"]
  a_fleet_fleet__network_K3s__routeros_internet_access["routeros/internet-access"]
end
subgraph s_fleet_fleet__network_Management["network: Management"]
  a_fleet_fleet__network_Management__routeros_internet_access["routeros/internet-access"]
end
subgraph s_fleet_fleet__network_Servers["network: Servers"]
  a_fleet_fleet__network_Servers__routeros_internet_access["routeros/internet-access"]
end
subgraph s_fleet_fleet__network_Trusted["network: Trusted"]
  a_fleet_fleet__network_Trusted__routeros_internet_access["routeros/internet-access"]
end
s_fleet_fleet__host_fw13["host: fw13"]
s_fleet_fleet__host_node1["host: node1"]
s_fleet_fleet__host_vulkan["host: vulkan"]
s_fleet_fleet__routerosDevice_capxr0["routerosDevice: capxr0"]
s_fleet_fleet__routerosDevice_capxr1["routerosDevice: capxr1"]
s_fleet_fleet__routerosDevice_crs320["routerosDevice: crs320"]
s_fleet_fleet__routerosDevice_rb5009["routerosDevice: rb5009"]
a_cluster_prd__fleet_fleet__prd --> p_firewall
a_cluster_prd__fleet_fleet__kubernetes_cilium --> p_firewall_ports
a_cluster_prd__fleet_fleet__kubernetes_cilium_bgp --> p_firewall
a_cluster_prd__fleet_fleet__kubernetes_external_dns --> p_firewall
a_cluster_prd__fleet_fleet__kubernetes_kopiur --> p_app_datasets
a_cluster_prd__fleet_fleet__kubernetes_victoria_metrics --> p_firewall_ports
a_cluster_prd__fleet_fleet__kubernetes_opentelemetry_collector_syslog --> p_firewall
a_cluster_prd__fleet_fleet__kubernetes_mktxp --> p_firewall
a_cluster_prd__fleet_fleet__kubernetes_home_assistant_home_assistant --> p_firewall
a_cluster_prd__fleet_fleet__kubernetes_home_assistant_zigbee2mqtt --> p_firewall
a_cluster_prd__fleet_fleet__kubernetes_home_assistant_frigate --> p_app_datasets
a_cluster_prd__fleet_fleet__kubernetes_home_assistant_frigate --> p_firewall
a_cluster_prd__fleet_fleet__kubernetes_media_plex --> p_firewall
a_fleet_fleet__host_k3s_prd_0__k3s_prd_0 --> p_firewall_ports
a_fleet_fleet__host_k3s_prd_0__k3s_server --> p_k3s_nodes
a_fleet_fleet__host_test_vm__k3s_server --> p_k3s_nodes
a_fleet_fleet__network_Guest__routeros_internet_access --> p_firewall
a_fleet_fleet__network_IotInternet__routeros_internet_access --> p_firewall
a_fleet_fleet__network_IotLocal__routeros_internet_access --> p_firewall
a_fleet_fleet__network_K3s__routeros_internet_access --> p_firewall
a_fleet_fleet__network_Management__routeros_internet_access --> p_firewall
a_fleet_fleet__network_Servers__routeros_internet_access --> p_firewall
a_fleet_fleet__network_Trusted__routeros_internet_access --> p_firewall
p_firewall_ports --> s_cluster_prd__fleet_fleet
p_k3s_nodes --> s_cluster_prd__fleet_fleet
p_app_datasets --> s_fleet_fleet__host_fw13
p_k3s_nodes --> s_fleet_fleet__host_fw13
p_app_datasets --> s_fleet_fleet__host_k3s_prd_0
p_k3s_nodes --> s_fleet_fleet__host_k3s_prd_0
p_app_datasets --> s_fleet_fleet__host_node1
p_k3s_nodes --> s_fleet_fleet__host_node1
p_app_datasets --> s_fleet_fleet__host_test_vm
p_k3s_nodes --> s_fleet_fleet__host_test_vm
p_app_datasets --> s_fleet_fleet__host_vulkan
p_k3s_nodes --> s_fleet_fleet__host_vulkan
p_firewall --> s_fleet_fleet__routerosDevice_capxr0
p_firewall --> s_fleet_fleet__routerosDevice_capxr1
p_firewall --> s_fleet_fleet__routerosDevice_crs320
p_firewall --> s_fleet_fleet__routerosDevice_rb5009
style p_firewall_ports fill:#339D9B,stroke:#339D9B,color:#1f2328
style p_k3s_nodes fill:#339D9B,stroke:#339D9B,color:#1f2328
style p_app_datasets fill:#339D9B,stroke:#339D9B,color:#1f2328
style p_firewall fill:#339D9B,stroke:#339D9B,color:#1f2328
style a_cluster_prd__fleet_fleet__prd fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_cilium fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_cilium_bgp fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_external_dns fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_kopiur fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_victoria_metrics fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_opentelemetry_collector_syslog fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_mktxp fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_home_assistant_home_assistant fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_home_assistant_zigbee2mqtt fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_home_assistant_frigate fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_cluster_prd__fleet_fleet__kubernetes_media_plex fill:#a475f9,stroke:#a475f9,color:#1f2328
style a_fleet_fleet__host_k3s_prd_0__k3s_prd_0 fill:#2da44e,stroke:#2da44e,color:#1f2328
style a_fleet_fleet__host_k3s_prd_0__k3s_server fill:#2da44e,stroke:#2da44e,color:#1f2328
style a_fleet_fleet__host_test_vm__k3s_server fill:#2da44e,stroke:#2da44e,color:#1f2328
style a_fleet_fleet__network_Guest__routeros_internet_access fill:#bf8700,stroke:#bf8700,color:#1f2328
style a_fleet_fleet__network_IotInternet__routeros_internet_access fill:#bf8700,stroke:#bf8700,color:#1f2328
style a_fleet_fleet__network_IotLocal__routeros_internet_access fill:#bf8700,stroke:#bf8700,color:#1f2328
style a_fleet_fleet__network_K3s__routeros_internet_access fill:#bf8700,stroke:#bf8700,color:#1f2328
style a_fleet_fleet__network_Management__routeros_internet_access fill:#bf8700,stroke:#bf8700,color:#1f2328
style a_fleet_fleet__network_Servers__routeros_internet_access fill:#bf8700,stroke:#bf8700,color:#1f2328
style a_fleet_fleet__network_Trusted__routeros_internet_access fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__host_fw13 fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__host_node1 fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__host_vulkan fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__routerosDevice_capxr0 fill:#fa4549,stroke:#fa4549,color:#1f2328
style s_fleet_fleet__routerosDevice_capxr1 fill:#fa4549,stroke:#fa4549,color:#1f2328
style s_fleet_fleet__routerosDevice_crs320 fill:#fa4549,stroke:#fa4549,color:#1f2328
style s_fleet_fleet__routerosDevice_rb5009 fill:#fa4549,stroke:#fa4549,color:#1f2328
```

## Who feeds whom

The same pipes from scope to scope: an arrow from A to B means a
`pipe.collect` at B matches A, and A emits into that pipe (the
emitting aspects are in the view above). A scope's own
emissions into a pipe it collects draw no arrow. Collect
predicates are evaluated here; later stages such as
`pipe.filter` are not, so a value may still be dropped at the
scope an arrow reaches.

```mermaid
graph LR
s_fleet_fleet__host_k3s_prd_0["host: k3s-prd-0"]
s_cluster_prd__fleet_fleet["cluster: prd"]
s_fleet_fleet__host_test_vm["host: test-vm"]
s_fleet_fleet__host_fw13["host: fw13"]
s_fleet_fleet__host_node1["host: node1"]
s_fleet_fleet__host_vulkan["host: vulkan"]
s_fleet_fleet__network_Guest["network: Guest"]
s_fleet_fleet__routerosDevice_capxr0["routerosDevice: capxr0"]
s_fleet_fleet__network_IotInternet["network: IotInternet"]
s_fleet_fleet__network_IotLocal["network: IotLocal"]
s_fleet_fleet__network_K3s["network: K3s"]
s_fleet_fleet__network_Management["network: Management"]
s_fleet_fleet__network_Servers["network: Servers"]
s_fleet_fleet__network_Trusted["network: Trusted"]
s_fleet_fleet__routerosDevice_capxr1["routerosDevice: capxr1"]
s_fleet_fleet__routerosDevice_crs320["routerosDevice: crs320"]
s_fleet_fleet__routerosDevice_rb5009["routerosDevice: rb5009"]
s_fleet_fleet__host_k3s_prd_0 -->|firewall-ports| s_cluster_prd__fleet_fleet
s_fleet_fleet__host_k3s_prd_0 -->|k3s-nodes| s_cluster_prd__fleet_fleet
s_fleet_fleet__host_test_vm -->|k3s-nodes| s_cluster_prd__fleet_fleet
s_fleet_fleet__host_k3s_prd_0 -->|k3s-nodes| s_fleet_fleet__host_fw13
s_fleet_fleet__host_test_vm -->|k3s-nodes| s_fleet_fleet__host_fw13
s_fleet_fleet__host_test_vm -->|k3s-nodes| s_fleet_fleet__host_k3s_prd_0
s_fleet_fleet__host_k3s_prd_0 -->|k3s-nodes| s_fleet_fleet__host_node1
s_fleet_fleet__host_test_vm -->|k3s-nodes| s_fleet_fleet__host_node1
s_fleet_fleet__host_k3s_prd_0 -->|k3s-nodes| s_fleet_fleet__host_test_vm
s_fleet_fleet__host_k3s_prd_0 -->|k3s-nodes| s_fleet_fleet__host_vulkan
s_fleet_fleet__host_test_vm -->|k3s-nodes| s_fleet_fleet__host_vulkan
s_cluster_prd__fleet_fleet -->|app-datasets| s_fleet_fleet__host_fw13
s_cluster_prd__fleet_fleet -->|app-datasets| s_fleet_fleet__host_k3s_prd_0
s_cluster_prd__fleet_fleet -->|app-datasets| s_fleet_fleet__host_node1
s_cluster_prd__fleet_fleet -->|app-datasets| s_fleet_fleet__host_test_vm
s_cluster_prd__fleet_fleet -->|app-datasets| s_fleet_fleet__host_vulkan
s_fleet_fleet__network_Guest -->|firewall| s_fleet_fleet__routerosDevice_capxr0
s_fleet_fleet__network_IotInternet -->|firewall| s_fleet_fleet__routerosDevice_capxr0
s_fleet_fleet__network_IotLocal -->|firewall| s_fleet_fleet__routerosDevice_capxr0
s_fleet_fleet__network_K3s -->|firewall| s_fleet_fleet__routerosDevice_capxr0
s_fleet_fleet__network_Management -->|firewall| s_fleet_fleet__routerosDevice_capxr0
s_fleet_fleet__network_Servers -->|firewall| s_fleet_fleet__routerosDevice_capxr0
s_fleet_fleet__network_Trusted -->|firewall| s_fleet_fleet__routerosDevice_capxr0
s_cluster_prd__fleet_fleet -->|firewall| s_fleet_fleet__routerosDevice_capxr0
s_fleet_fleet__network_Guest -->|firewall| s_fleet_fleet__routerosDevice_capxr1
s_fleet_fleet__network_IotInternet -->|firewall| s_fleet_fleet__routerosDevice_capxr1
s_fleet_fleet__network_IotLocal -->|firewall| s_fleet_fleet__routerosDevice_capxr1
s_fleet_fleet__network_K3s -->|firewall| s_fleet_fleet__routerosDevice_capxr1
s_fleet_fleet__network_Management -->|firewall| s_fleet_fleet__routerosDevice_capxr1
s_fleet_fleet__network_Servers -->|firewall| s_fleet_fleet__routerosDevice_capxr1
s_fleet_fleet__network_Trusted -->|firewall| s_fleet_fleet__routerosDevice_capxr1
s_cluster_prd__fleet_fleet -->|firewall| s_fleet_fleet__routerosDevice_capxr1
s_fleet_fleet__network_Guest -->|firewall| s_fleet_fleet__routerosDevice_crs320
s_fleet_fleet__network_IotInternet -->|firewall| s_fleet_fleet__routerosDevice_crs320
s_fleet_fleet__network_IotLocal -->|firewall| s_fleet_fleet__routerosDevice_crs320
s_fleet_fleet__network_K3s -->|firewall| s_fleet_fleet__routerosDevice_crs320
s_fleet_fleet__network_Management -->|firewall| s_fleet_fleet__routerosDevice_crs320
s_fleet_fleet__network_Servers -->|firewall| s_fleet_fleet__routerosDevice_crs320
s_fleet_fleet__network_Trusted -->|firewall| s_fleet_fleet__routerosDevice_crs320
s_cluster_prd__fleet_fleet -->|firewall| s_fleet_fleet__routerosDevice_crs320
s_fleet_fleet__network_Guest -->|firewall| s_fleet_fleet__routerosDevice_rb5009
s_fleet_fleet__network_IotInternet -->|firewall| s_fleet_fleet__routerosDevice_rb5009
s_fleet_fleet__network_IotLocal -->|firewall| s_fleet_fleet__routerosDevice_rb5009
s_fleet_fleet__network_K3s -->|firewall| s_fleet_fleet__routerosDevice_rb5009
s_fleet_fleet__network_Management -->|firewall| s_fleet_fleet__routerosDevice_rb5009
s_fleet_fleet__network_Servers -->|firewall| s_fleet_fleet__routerosDevice_rb5009
s_fleet_fleet__network_Trusted -->|firewall| s_fleet_fleet__routerosDevice_rb5009
s_cluster_prd__fleet_fleet -->|firewall| s_fleet_fleet__routerosDevice_rb5009
linkStyle 0 stroke:#fa4549,stroke-width:2px
linkStyle 1 stroke:#2da44e,stroke-width:2px
linkStyle 2 stroke:#2da44e,stroke-width:2px
linkStyle 3 stroke:#2da44e,stroke-width:2px
linkStyle 4 stroke:#2da44e,stroke-width:2px
linkStyle 5 stroke:#2da44e,stroke-width:2px
linkStyle 6 stroke:#2da44e,stroke-width:2px
linkStyle 7 stroke:#2da44e,stroke-width:2px
linkStyle 8 stroke:#2da44e,stroke-width:2px
linkStyle 9 stroke:#2da44e,stroke-width:2px
linkStyle 10 stroke:#2da44e,stroke-width:2px
linkStyle 11 stroke:#a475f9,stroke-width:2px
linkStyle 12 stroke:#a475f9,stroke-width:2px
linkStyle 13 stroke:#a475f9,stroke-width:2px
linkStyle 14 stroke:#a475f9,stroke-width:2px
linkStyle 15 stroke:#a475f9,stroke-width:2px
linkStyle 16 stroke:#e16f24,stroke-width:2px
linkStyle 17 stroke:#e16f24,stroke-width:2px
linkStyle 18 stroke:#e16f24,stroke-width:2px
linkStyle 19 stroke:#e16f24,stroke-width:2px
linkStyle 20 stroke:#e16f24,stroke-width:2px
linkStyle 21 stroke:#e16f24,stroke-width:2px
linkStyle 22 stroke:#e16f24,stroke-width:2px
linkStyle 23 stroke:#e16f24,stroke-width:2px
linkStyle 24 stroke:#e16f24,stroke-width:2px
linkStyle 25 stroke:#e16f24,stroke-width:2px
linkStyle 26 stroke:#e16f24,stroke-width:2px
linkStyle 27 stroke:#e16f24,stroke-width:2px
linkStyle 28 stroke:#e16f24,stroke-width:2px
linkStyle 29 stroke:#e16f24,stroke-width:2px
linkStyle 30 stroke:#e16f24,stroke-width:2px
linkStyle 31 stroke:#e16f24,stroke-width:2px
linkStyle 32 stroke:#e16f24,stroke-width:2px
linkStyle 33 stroke:#e16f24,stroke-width:2px
linkStyle 34 stroke:#e16f24,stroke-width:2px
linkStyle 35 stroke:#e16f24,stroke-width:2px
linkStyle 36 stroke:#e16f24,stroke-width:2px
linkStyle 37 stroke:#e16f24,stroke-width:2px
linkStyle 38 stroke:#e16f24,stroke-width:2px
linkStyle 39 stroke:#e16f24,stroke-width:2px
linkStyle 40 stroke:#e16f24,stroke-width:2px
linkStyle 41 stroke:#e16f24,stroke-width:2px
linkStyle 42 stroke:#e16f24,stroke-width:2px
linkStyle 43 stroke:#e16f24,stroke-width:2px
linkStyle 44 stroke:#e16f24,stroke-width:2px
linkStyle 45 stroke:#e16f24,stroke-width:2px
linkStyle 46 stroke:#e16f24,stroke-width:2px
linkStyle 47 stroke:#e16f24,stroke-width:2px
style s_fleet_fleet__host_k3s_prd_0 fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_cluster_prd__fleet_fleet fill:#a475f9,stroke:#a475f9,color:#1f2328
style s_fleet_fleet__host_test_vm fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__host_fw13 fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__host_node1 fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__host_vulkan fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__network_Guest fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__routerosDevice_capxr0 fill:#fa4549,stroke:#fa4549,color:#1f2328
style s_fleet_fleet__network_IotInternet fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_IotLocal fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_K3s fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_Management fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_Servers fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_Trusted fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__routerosDevice_capxr1 fill:#fa4549,stroke:#fa4549,color:#1f2328
style s_fleet_fleet__routerosDevice_crs320 fill:#fa4549,stroke:#fa4549,color:#1f2328
style s_fleet_fleet__routerosDevice_rb5009 fill:#fa4549,stroke:#fa4549,color:#1f2328
```
