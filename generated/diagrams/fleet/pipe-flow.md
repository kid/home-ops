# Pipe flow

## Pipes

Which scopes feed which through `pipe.collect`
(`modules/den/policies/pipes.nix`, `firewall-ports.nix`). Each
circle is a pipe: arrows in come from scopes emitting that quirk,
arrows out go to scopes collecting it. A scope that does both (e.g.
k3s-prd-0 and `k3s-nodes`) only receives the other emitters' values;
it never collects its own. Collect predicates and filters are not
evaluated, so an arrow means the pipe reaches the scope, not that a
value survives the filter.

```mermaid
graph LR
p_firewall_ports(("firewall-ports"))
p_k3s_nodes(("k3s-nodes"))
p_app_datasets(("app-datasets"))
p_firewall(("firewall"))
subgraph kind_cluster["cluster"]
  s_cluster_prd__fleet_fleet["prd"]
end
subgraph kind_host["host"]
  s_fleet_fleet__host_k3s_prd_0["k3s-prd-0"]
  s_fleet_fleet__host_test_vm["test-vm"]
  s_fleet_fleet__host_fw13["fw13"]
  s_fleet_fleet__host_node1["node1"]
  s_fleet_fleet__host_vulkan["vulkan"]
end
subgraph kind_network["network"]
  s_fleet_fleet__network_Guest["Guest"]
  s_fleet_fleet__network_IotInternet["IotInternet"]
  s_fleet_fleet__network_IotLocal["IotLocal"]
  s_fleet_fleet__network_K3s["K3s"]
  s_fleet_fleet__network_Management["Management"]
  s_fleet_fleet__network_Servers["Servers"]
  s_fleet_fleet__network_Storage["Storage"]
  s_fleet_fleet__network_Trusted["Trusted"]
end
subgraph kind_routerosDevice["routerosDevice"]
  s_fleet_fleet__routerosDevice_crs320["crs320"]
  s_fleet_fleet__routerosDevice_rb5009["rb5009"]
end
s_cluster_prd__fleet_fleet --> p_firewall
s_cluster_prd__fleet_fleet --> p_firewall_ports
s_cluster_prd__fleet_fleet --> p_app_datasets
s_fleet_fleet__host_k3s_prd_0 --> p_firewall_ports
s_fleet_fleet__host_k3s_prd_0 --> p_k3s_nodes
s_fleet_fleet__host_test_vm --> p_k3s_nodes
s_fleet_fleet__network_Guest --> p_firewall
s_fleet_fleet__network_IotInternet --> p_firewall
s_fleet_fleet__network_IotLocal --> p_firewall
s_fleet_fleet__network_K3s --> p_firewall
s_fleet_fleet__network_Management --> p_firewall
s_fleet_fleet__network_Servers --> p_firewall
s_fleet_fleet__network_Storage --> p_firewall
s_fleet_fleet__network_Trusted --> p_firewall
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
p_firewall --> s_fleet_fleet__routerosDevice_crs320
p_firewall --> s_fleet_fleet__routerosDevice_rb5009
style p_firewall_ports fill:#339D9B,stroke:#339D9B,color:#1f2328
style p_k3s_nodes fill:#339D9B,stroke:#339D9B,color:#1f2328
style p_app_datasets fill:#339D9B,stroke:#339D9B,color:#1f2328
style p_firewall fill:#339D9B,stroke:#339D9B,color:#1f2328
style s_cluster_prd__fleet_fleet fill:#a475f9,stroke:#a475f9,color:#1f2328
style s_fleet_fleet__host_k3s_prd_0 fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__host_test_vm fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__network_Guest fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_IotInternet fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_IotLocal fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_K3s fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_Management fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_Servers fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_Storage fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__network_Trusted fill:#bf8700,stroke:#bf8700,color:#1f2328
style s_fleet_fleet__host_fw13 fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__host_node1 fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__host_vulkan fill:#2da44e,stroke:#2da44e,color:#1f2328
style s_fleet_fleet__routerosDevice_crs320 fill:#fa4549,stroke:#fa4549,color:#1f2328
style s_fleet_fleet__routerosDevice_rb5009 fill:#fa4549,stroke:#fa4549,color:#1f2328
```
