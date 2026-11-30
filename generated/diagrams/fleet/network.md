# Network

## Topology

Every VLAN behind the router, with the devices that have a static
lease on it (`modules/inventory/networks.nix`, `devices.nix`, and
the hosts' and RouterOS devices' own entries), and each cluster:
its nodes' VLAN, its BGP session with the router and the
LoadBalancer pool it advertises (`modules/fleet/clusters/`).

```mermaid
graph TD
internet((Internet))
n_rb5009["rb5009 · router"]
internet ---|WAN| n_rb5009
style n_rb5009 fill:#424a53,stroke:#424a53,color:#1f2328
subgraph n_vlan_Servers["Servers · VLAN 10 · 10.0.10.0/24"]
  direction LR
  n_Servers_node1["node1<br/>10.0.10.11"]
end
style n_vlan_Servers stroke:#fa4549
style n_Servers_node1 fill:#fa4549,stroke:#fa4549,color:#1f2328
subgraph n_vlan_Storage["Storage · VLAN 20 · 10.0.20.0/24"]
  direction LR
  n_Storage_k3s_prd_0["k3s-prd-0<br/>10.0.20.40"]
end
style n_vlan_Storage stroke:#e16f24
style n_Storage_k3s_prd_0 fill:#e16f24,stroke:#e16f24,color:#1f2328
subgraph n_vlan_K3s["K3s · VLAN 40 · 10.0.40.0/24"]
  direction LR
  n_K3s_k3s_prd_0["k3s-prd-0<br/>10.0.40.40"]
end
style n_vlan_K3s stroke:#bf8700
style n_K3s_k3s_prd_0 fill:#bf8700,stroke:#bf8700,color:#1f2328
subgraph n_vlan_IotLocal["IotLocal · VLAN 50 · 10.0.50.0/24"]
  direction LR
  n_IotLocal_doorbell["doorbell<br/>10.0.50.10"]
  n_IotLocal_litters_camera["litters camera<br/>10.0.50.11"]
  n_IotLocal_LGwebOSTV["LGwebOSTV<br/>10.0.50.20"]
  n_IotLocal_denon["denon<br/>10.0.50.21"]
  n_IotLocal_Somfy_Box["Somfy Box<br/>10.0.50.30"]
  n_IotLocal_uzg_01["uzg-01<br/>10.0.50.40"]
  n_IotLocal_sma_inverter["sma-inverter<br/>10.0.50.41"]
end
style n_vlan_IotLocal stroke:#2da44e
style n_IotLocal_doorbell fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_IotLocal_litters_camera fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_IotLocal_LGwebOSTV fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_IotLocal_denon fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_IotLocal_Somfy_Box fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_IotLocal_uzg_01 fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_IotLocal_sma_inverter fill:#2da44e,stroke:#2da44e,color:#1f2328
subgraph n_vlan_IotInternet["IotInternet · VLAN 51 · 10.0.51.0/24"]
  direction LR
  n_IotInternet_coreelec["coreelec<br/>10.0.51.20"]
  n_IotInternet_roborock_vacuum_a38["roborock-vacuum-a38<br/>10.0.51.30"]
  n_IotInternet_dreame_vacuum_r2465a["dreame_vacuum_r2465a<br/>10.0.51.31"]
end
style n_vlan_IotInternet stroke:#339D9B
style n_IotInternet_coreelec fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_IotInternet_roborock_vacuum_a38 fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_IotInternet_dreame_vacuum_r2465a fill:#339D9B,stroke:#339D9B,color:#1f2328
subgraph n_vlan_Management["Management · VLAN 99 · 10.99.0.0/16"]
  direction LR
  n_Management_crs320["crs320<br/>10.99.0.2"]
  n_Management_capxr0["capxr0<br/>10.99.0.10"]
  n_Management_capxr1["capxr1<br/>10.99.0.11"]
  n_Management_vulkan["vulkan<br/>10.99.0.20"]
  n_Management_pikvm["pikvm<br/>10.99.10.10"]
  n_Management_node1_ipmi["node1-ipmi<br/>10.99.10.11"]
end
style n_vlan_Management stroke:#218bff
style n_Management_crs320 fill:#218bff,stroke:#218bff,color:#1f2328
style n_Management_capxr0 fill:#218bff,stroke:#218bff,color:#1f2328
style n_Management_capxr1 fill:#218bff,stroke:#218bff,color:#1f2328
style n_Management_vulkan fill:#218bff,stroke:#218bff,color:#1f2328
style n_Management_pikvm fill:#218bff,stroke:#218bff,color:#1f2328
style n_Management_node1_ipmi fill:#218bff,stroke:#218bff,color:#1f2328
subgraph n_vlan_Trusted["Trusted · VLAN 100 · 10.0.100.0/24"]
  direction LR
  n_Trusted_vulkan["vulkan<br/>10.0.100.20"]
  n_Trusted_everything_presence_lite_20b1c4["everything-presence-lite-20b1c4<br/>10.0.100.108"]
  n_Trusted_prtsrv["prtsrv<br/>10.0.100.137"]
  n_Trusted_shield["shield<br/>10.0.100.212"]
end
style n_vlan_Trusted stroke:#a475f9
style n_Trusted_vulkan fill:#a475f9,stroke:#a475f9,color:#1f2328
style n_Trusted_everything_presence_lite_20b1c4 fill:#a475f9,stroke:#a475f9,color:#1f2328
style n_Trusted_prtsrv fill:#a475f9,stroke:#a475f9,color:#1f2328
style n_Trusted_shield fill:#a475f9,stroke:#a475f9,color:#1f2328
subgraph n_vlan_Guest["Guest · VLAN 101 · 10.0.101.0/24"]
  direction LR
  n_Guest_mbp["mbp<br/>10.0.101.50"]
end
style n_vlan_Guest stroke:#e85aad
style n_Guest_mbp fill:#e85aad,stroke:#e85aad,color:#1f2328
n_rb5009 -->|10.0.10.1| n_vlan_Servers
n_rb5009 -->|10.0.20.1| n_vlan_Storage
n_rb5009 -->|10.0.40.1| n_vlan_K3s
n_rb5009 -->|10.0.50.1| n_vlan_IotLocal
n_rb5009 -->|10.0.51.1| n_vlan_IotInternet
n_rb5009 -->|10.99.0.1| n_vlan_Management
n_rb5009 -->|10.0.100.1| n_vlan_Trusted
n_rb5009 -->|10.0.101.1| n_vlan_Guest
n_cluster_prd["cluster prd<br/>Cilium · AS 64513"]
n_vlan_K3s --- n_cluster_prd
style n_cluster_prd fill:#a475f9,stroke:#a475f9,color:#1f2328
n_rb5009 <-->|"BGP · AS 64512 at 10.0.40.1"| n_cluster_prd
n_pool_prd["LoadBalancer pool · 10.0.42.0/24<br/>apps-gateway 10.0.42.2<br/>kube-api 10.0.42.1"]
n_cluster_prd -->|advertises| n_pool_prd
style n_pool_prd fill:#339D9B,stroke:#339D9B,color:#1f2328
internet -.->|Cloudflare Tunnel| n_cluster_prd
```

## VLANs

| Network | VLAN | CIDR | Gateway | Domain | Internet | MTU |
| --- | --- | --- | --- | --- | --- | --- |
| Servers | 10 | 10.0.10.0/24 | 10.0.10.1 | srv.home.kidibox.net | yes | default |
| Storage | 20 | 10.0.20.0/24 | 10.0.20.1 | storage.home.kidibox.net | — | 9000 |
| K3s | 40 | 10.0.40.0/24 | 10.0.40.1 | k3s.home.kidibox.net | yes | default |
| IotLocal | 50 | 10.0.50.0/24 | 10.0.50.1 | iot-local.home.kidibox.net | no | default |
| IotInternet | 51 | 10.0.51.0/24 | 10.0.51.1 | iot-internet.home.kidibox.net | yes | default |
| Management | 99 | 10.99.0.0/16 | 10.99.0.1 | mgmt.home.kidibox.net | yes | default |
| Trusted | 100 | 10.0.100.0/24 | 10.0.100.1 | lan.home.kidibox.net | yes | default |
| Guest | 101 | 10.0.101.0/24 | 10.0.101.1 | iot.home.kidibox.net | yes | default |

## Cluster networks

| Cluster | Network | CIDR | Purpose | Pinned addresses |
| --- | --- | --- | --- | --- |
| prd | loadBalancer | 10.0.42.0/24 | Cilium BGP-advertised LoadBalancer IP pool | apps-gateway 10.0.42.2, kube-api 10.0.42.1 |
| prd | pods | 172.40.0.0/16 | k3s pod overlay network | — |
| prd | services | 172.42.0.0/16 | k3s service overlay network | coredns 172.42.0.10, vlsingle-journald 172.42.0.11 |

## Switch ports

### crs320

| Port | Connected to | Untagged | Tagged | Interface lists |
| --- | --- | --- | --- | --- |
| `ether1` | — | Trusted (100) | Management (99) | — |
| `ether2` | rb5009 | Management (99) | — | — |
| `ether7` | capxr1 | — | Servers (10), Storage (20), K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |
| `ether9` | capxr0 | — | Servers (10), Storage (20), K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |
| `ether10` | doorbell | IotLocal (50) | — | — |
| `ether11` | petdoor | IotInternet (51) | — | — |
| `ether14` | node1-ipmi | Management (99) | — | — |
| `ether16` | k3s-prd-0-kvm | Management (99) | — | — |
| `ether17` | oob | — | — | MANAGEMENT |
| `sfp-sfpplus1` | uplink to rb5009 | — | Servers (10), Storage (20), K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |
| `sfp-sfpplus3` | node1 | Servers (10) | — | — |
| `sfp-sfpplus4` | spare | — | Servers (10), Storage (20), K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |

### rb5009

| Port | Connected to | Untagged | Tagged | Interface lists |
| --- | --- | --- | --- | --- |
| `ether1` | k3s-prd-0 | K3s (40) | Storage (20) | — |
| `ether2` | switch | Management (99) | — | — |
| `ether3` | capxr1 | — | Servers (10), Storage (20), K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |
| `ether4` | capxr0 | — | Servers (10), Storage (20), K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |
| `ether5` | uzg-01 | IotLocal (50) | — | — |
| `ether6` | sma-inverter | IotLocal (50) | — | — |
| `ether7` | oob | — | — | MANAGEMENT |
| `ether8` | wan | — | — | WAN |
| `sfp-sfpplus1` | uplink to crs320 | — | Servers (10), Storage (20), K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |

