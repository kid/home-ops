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
  n_IotInternet_shield["shield<br/>10.0.51.21"]
  n_IotInternet_roborock_vacuum_a38["roborock-vacuum-a38<br/>10.0.51.30"]
  n_IotInternet_dreame_vacuum_r2465a["dreame_vacuum_r2465a<br/>10.0.51.31"]
end
style n_vlan_IotInternet stroke:#339D9B
style n_IotInternet_coreelec fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_IotInternet_shield fill:#339D9B,stroke:#339D9B,color:#1f2328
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
end
style n_vlan_Trusted stroke:#a475f9
style n_Trusted_vulkan fill:#a475f9,stroke:#a475f9,color:#1f2328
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

## Cabling

Every cable, from each RouterOS port's `peer`
(`modules/fleet/routeros/`), labelled with the port, the peer's
interface when it names one, and the VLANs the port carries; a
port with one untagged VLAN takes that VLAN's colour. Dotted: the
CAPsMAN Wi-Fi, radiated by the access points and joined by the
den.devices interfaces marked `wifi`, on their network's
passphrase group.

```mermaid
graph LR
c_crs320["crs320<br/>RouterOS switch"]
style c_crs320 fill:#eaeef2,stroke:#424a53,stroke-width:2px,color:#424a53
c_rb5009["rb5009<br/>RouterOS router"]
style c_rb5009 fill:#eaeef2,stroke:#424a53,stroke-width:2px,color:#424a53
c_vulkan["vulkan<br/>Trusted 10.0.100.20<br/>Management 10.99.0.20"]
style c_vulkan fill:#a475f9,stroke:#a475f9,color:#1f2328
c_doorbell["doorbell<br/>IotLocal 10.0.50.10"]
style c_doorbell fill:#2da44e,stroke:#2da44e,color:#1f2328
c_node1_ipmi["node1-ipmi<br/>Management 10.99.10.11"]
style c_node1_ipmi fill:#218bff,stroke:#218bff,color:#1f2328
c_node1["node1<br/>Servers 10.0.10.11"]
style c_node1 fill:#fa4549,stroke:#fa4549,color:#1f2328
c_k3s_prd_0["k3s-prd-0<br/>K3s 10.0.40.40<br/>Storage 10.0.20.40"]
style c_k3s_prd_0 fill:#bf8700,stroke:#bf8700,color:#1f2328
c_capxr1["capxr1<br/>Management 10.99.0.11"]
style c_capxr1 fill:#218bff,stroke:#218bff,color:#1f2328
c_capxr0["capxr0<br/>Management 10.99.0.10"]
style c_capxr0 fill:#218bff,stroke:#218bff,color:#1f2328
c_uzg_01["uzg-01<br/>IotLocal 10.0.50.40"]
style c_uzg_01 fill:#2da44e,stroke:#2da44e,color:#1f2328
c_sma_inverter["sma-inverter<br/>IotLocal 10.0.50.41"]
style c_sma_inverter fill:#2da44e,stroke:#2da44e,color:#1f2328
c_internet((Internet))
c_LGwebOSTV["LGwebOSTV<br/>IotLocal 10.0.50.20"]
style c_LGwebOSTV fill:#2da44e,stroke:#2da44e,color:#1f2328
c_Somfy_Box["Somfy Box<br/>IotLocal 10.0.50.30"]
style c_Somfy_Box fill:#2da44e,stroke:#2da44e,color:#1f2328
c_coreelec["coreelec<br/>IotInternet 10.0.51.20"]
style c_coreelec fill:#339D9B,stroke:#339D9B,color:#1f2328
c_denon["denon<br/>IotLocal 10.0.50.21"]
style c_denon fill:#2da44e,stroke:#2da44e,color:#1f2328
c_dreame_vacuum_r2465a["dreame_vacuum_r2465a<br/>IotInternet 10.0.51.31"]
style c_dreame_vacuum_r2465a fill:#339D9B,stroke:#339D9B,color:#1f2328
c_litters_camera["litters camera<br/>IotLocal 10.0.50.11"]
style c_litters_camera fill:#2da44e,stroke:#2da44e,color:#1f2328
c_mbp["mbp<br/>Guest 10.0.101.50"]
style c_mbp fill:#e85aad,stroke:#e85aad,color:#1f2328
c_roborock_vacuum_a38["roborock-vacuum-a38<br/>IotInternet 10.0.51.30"]
style c_roborock_vacuum_a38 fill:#339D9B,stroke:#339D9B,color:#1f2328
c_shield["shield<br/>IotInternet 10.0.51.21"]
style c_shield fill:#339D9B,stroke:#339D9B,color:#1f2328
wifi(("Wi-Fi<br/>CAPsMAN on rb5009"))
style wifi fill:#eaeef2,stroke:#424a53,color:#424a53
c_crs320 ---|"ether1 · Trusted · Management tagged"| c_vulkan
c_crs320 ---|"ether10 · IotLocal"| c_doorbell
c_crs320 ---|"ether14 · Management"| c_node1_ipmi
c_crs320 ---|"sfp-sfpplus3 · Servers"| c_node1
c_rb5009 ---|"ether1 · K3s · Storage tagged"| c_k3s_prd_0
c_rb5009 ---|"ether2 ↔ ether2 · Management"| c_crs320
c_rb5009 ---|"ether3 ↔ ether1 · all tagged"| c_capxr1
c_rb5009 ---|"ether4 ↔ ether1 · all tagged"| c_capxr0
c_rb5009 ---|"ether5 · IotLocal"| c_uzg_01
c_rb5009 ---|"ether6 · IotLocal"| c_sma_inverter
c_rb5009 ---|"ether8 · WAN"| c_internet
c_rb5009 ---|"sfp-sfpplus1 ↔ sfp-sfpplus1 · all tagged"| c_crs320
c_capxr0 -.- wifi
c_capxr1 -.- wifi
wifi -.-|IotLocal| c_LGwebOSTV
wifi -.-|IotLocal| c_Somfy_Box
wifi -.-|IotInternet| c_coreelec
wifi -.-|IotLocal| c_denon
wifi -.-|IotInternet| c_dreame_vacuum_r2465a
wifi -.-|IotLocal| c_litters_camera
wifi -.-|Guest| c_mbp
wifi -.-|IotInternet| c_roborock_vacuum_a38
wifi -.-|IotInternet| c_shield
linkStyle 0 stroke:#424a53,stroke-width:2px
linkStyle 1 stroke:#2da44e,stroke-width:2px
linkStyle 2 stroke:#218bff,stroke-width:2px
linkStyle 3 stroke:#fa4549,stroke-width:2px
linkStyle 4 stroke:#424a53,stroke-width:2px
linkStyle 5 stroke:#218bff,stroke-width:2px
linkStyle 6 stroke:#424a53,stroke-width:2px
linkStyle 7 stroke:#424a53,stroke-width:2px
linkStyle 8 stroke:#2da44e,stroke-width:2px
linkStyle 9 stroke:#2da44e,stroke-width:2px
linkStyle 10 stroke:#424a53,stroke-width:2px
linkStyle 11 stroke:#424a53,stroke-width:2px
linkStyle 12 stroke:#424a53,stroke-width:2px
linkStyle 13 stroke:#424a53,stroke-width:2px
linkStyle 14 stroke:#2da44e,stroke-width:2px
linkStyle 15 stroke:#2da44e,stroke-width:2px
linkStyle 16 stroke:#339D9B,stroke-width:2px
linkStyle 17 stroke:#2da44e,stroke-width:2px
linkStyle 18 stroke:#339D9B,stroke-width:2px
linkStyle 19 stroke:#2da44e,stroke-width:2px
linkStyle 20 stroke:#e85aad,stroke-width:2px
linkStyle 21 stroke:#339D9B,stroke-width:2px
linkStyle 22 stroke:#339D9B,stroke-width:2px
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
| `ether1` | vulkan | Trusted (100) | Management (99) | — |
| `ether2` | rb5009 | Management (99) | — | — |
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

