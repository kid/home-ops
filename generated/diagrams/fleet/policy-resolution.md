# Policy resolution

## Policies

The scope tree with, on each edge, the policy that created the
scope it points to.

```mermaid
graph TD
  flake(["flake"])
  cluster_prd_fleet_fleet["cluster: prd"]
  fleet_fleet(["fleet: fleet"])
  fleet_fleet_host_fw13["host: fw13"]
  fleet_fleet_host_fw13_user_kid(["user: kid"])
  fleet_fleet_host_k3s_prd_0["host: k3s-prd-0"]
  fleet_fleet_host_k3s_prd_0_user_kid(["user: kid"])
  fleet_fleet_host_node1["host: node1"]
  fleet_fleet_host_node1_user_kid(["user: kid"])
  fleet_fleet_host_test_vm["host: test-vm"]
  fleet_fleet_host_vulkan["host: vulkan"]
  fleet_fleet_host_vulkan_user_kid(["user: kid"])
  fleet_fleet_network_Guest["network: Guest"]
  fleet_fleet_network_IotInternet["network: IotInternet"]
  fleet_fleet_network_IotLocal["network: IotLocal"]
  fleet_fleet_network_K3s["network: K3s"]
  fleet_fleet_network_Management["network: Management"]
  fleet_fleet_network_Servers["network: Servers"]
  fleet_fleet_network_Trusted["network: Trusted"]
  fleet_fleet_routerosDevice_capxr0["routerosDevice: capxr0"]
  fleet_fleet_routerosDevice_capxr1["routerosDevice: capxr1"]
  fleet_fleet_routerosDevice_crs320["routerosDevice: crs320"]
  fleet_fleet_routerosDevice_rb5009["routerosDevice: rb5009"]
  fleet_fleet_tofuStack_cloudflare["tofuStack: cloudflare"]
  fleet_fleet_tofuStack_github["tofuStack: github"]
  system_x86_64_linux["flake-system: system=x86_64-linux"]

  fleet_fleet -->|fleet-to-clusters| cluster_prd_fleet_fleet
  flake -->|to-fleet| fleet_fleet
  fleet_fleet -->|fleet-to-hosts| fleet_fleet_host_fw13
  fleet_fleet_host_fw13 -->|acl-users| fleet_fleet_host_fw13_user_kid
  fleet_fleet -->|fleet-to-hosts| fleet_fleet_host_k3s_prd_0
  fleet_fleet_host_k3s_prd_0 -->|acl-users| fleet_fleet_host_k3s_prd_0_user_kid
  fleet_fleet -->|fleet-to-hosts| fleet_fleet_host_node1
  fleet_fleet_host_node1 -->|acl-users| fleet_fleet_host_node1_user_kid
  fleet_fleet -->|fleet-to-hosts| fleet_fleet_host_test_vm
  fleet_fleet -->|fleet-to-hosts| fleet_fleet_host_vulkan
  fleet_fleet_host_vulkan -->|acl-users| fleet_fleet_host_vulkan_user_kid
  fleet_fleet -->|fleet-to-networks| fleet_fleet_network_Guest
  fleet_fleet -->|fleet-to-networks| fleet_fleet_network_IotInternet
  fleet_fleet -->|fleet-to-networks| fleet_fleet_network_IotLocal
  fleet_fleet -->|fleet-to-networks| fleet_fleet_network_K3s
  fleet_fleet -->|fleet-to-networks| fleet_fleet_network_Management
  fleet_fleet -->|fleet-to-networks| fleet_fleet_network_Servers
  fleet_fleet -->|fleet-to-networks| fleet_fleet_network_Trusted
  fleet_fleet -->|fleet-to-routeros-devices| fleet_fleet_routerosDevice_capxr0
  fleet_fleet -->|fleet-to-routeros-devices| fleet_fleet_routerosDevice_capxr1
  fleet_fleet -->|fleet-to-routeros-devices| fleet_fleet_routerosDevice_crs320
  fleet_fleet -->|fleet-to-routeros-devices| fleet_fleet_routerosDevice_rb5009
  fleet_fleet -->|fleet-to-tofu-stacks| fleet_fleet_tofuStack_cloudflare
  fleet_fleet -->|fleet-to-tofu-stacks| fleet_fleet_tofuStack_github
  flake -->|flake-to-systems| system_x86_64_linux

  style flake fill:#218bff,stroke:#218bff,color:#1f2328
  style cluster_prd_fleet_fleet fill:#a475f9,stroke:#a475f9,color:#1f2328
  style fleet_fleet fill:#218bff,stroke:#218bff,color:#1f2328
  style fleet_fleet_host_fw13 fill:#2da44e,stroke:#2da44e,color:#1f2328
  style fleet_fleet_host_fw13_user_kid fill:#e16f24,stroke:#e16f24,color:#1f2328
  style fleet_fleet_host_k3s_prd_0 fill:#2da44e,stroke:#2da44e,color:#1f2328
  style fleet_fleet_host_k3s_prd_0_user_kid fill:#e16f24,stroke:#e16f24,color:#1f2328
  style fleet_fleet_host_node1 fill:#2da44e,stroke:#2da44e,color:#1f2328
  style fleet_fleet_host_node1_user_kid fill:#e16f24,stroke:#e16f24,color:#1f2328
  style fleet_fleet_host_test_vm fill:#2da44e,stroke:#2da44e,color:#1f2328
  style fleet_fleet_host_vulkan fill:#2da44e,stroke:#2da44e,color:#1f2328
  style fleet_fleet_host_vulkan_user_kid fill:#e16f24,stroke:#e16f24,color:#1f2328
  style fleet_fleet_network_Guest fill:#bf8700,stroke:#bf8700,color:#1f2328
  style fleet_fleet_network_IotInternet fill:#bf8700,stroke:#bf8700,color:#1f2328
  style fleet_fleet_network_IotLocal fill:#bf8700,stroke:#bf8700,color:#1f2328
  style fleet_fleet_network_K3s fill:#bf8700,stroke:#bf8700,color:#1f2328
  style fleet_fleet_network_Management fill:#bf8700,stroke:#bf8700,color:#1f2328
  style fleet_fleet_network_Servers fill:#bf8700,stroke:#bf8700,color:#1f2328
  style fleet_fleet_network_Trusted fill:#bf8700,stroke:#bf8700,color:#1f2328
  style fleet_fleet_routerosDevice_capxr0 fill:#fa4549,stroke:#fa4549,color:#1f2328
  style fleet_fleet_routerosDevice_capxr1 fill:#fa4549,stroke:#fa4549,color:#1f2328
  style fleet_fleet_routerosDevice_crs320 fill:#fa4549,stroke:#fa4549,color:#1f2328
  style fleet_fleet_routerosDevice_rb5009 fill:#fa4549,stroke:#fa4549,color:#1f2328
  style fleet_fleet_tofuStack_cloudflare fill:#e85aad,stroke:#e85aad,color:#1f2328
  style fleet_fleet_tofuStack_github fill:#e85aad,stroke:#e85aad,color:#1f2328
  style system_x86_64_linux fill:#339D9B,stroke:#339D9B,color:#1f2328
```
