# Network

## Topology

Every VLAN behind the router, with the devices that have a static
lease on it (`modules/inventory/networks.nix`, `devices.nix`, and
the hosts' and RouterOS devices' own entries), and each cluster:
its nodes' VLAN, its BGP session with the router and the
LoadBalancer pool it advertises (`modules/fleet/clusters/`).

```mermaid
graph LR
internet((Internet))
n_rb5009["rb5009 · router"]
internet ---|WAN| n_rb5009
style n_rb5009 fill:#424a53,stroke:#424a53,color:#1f2328
subgraph n_vlan_K3s["K3s · VLAN 40 · 10.0.40.0/24"]
  direction TB
  n_K3s_k3s_prd_0["k3s-prd-0<br/>10.0.40.40"]
  n_K3s_k3s_prd_1["k3s-prd-1<br/>10.0.40.50"]
end
style n_vlan_K3s stroke:#fa4549
style n_K3s_k3s_prd_0 fill:#fa4549,stroke:#fa4549,color:#1f2328
style n_K3s_k3s_prd_1 fill:#fa4549,stroke:#fa4549,color:#1f2328
subgraph n_vlan_IotLocal["IotLocal · VLAN 50 · 10.0.50.0/24"]
  direction TB
  n_IotLocal_doorbell["doorbell<br/>10.0.50.10"]
  n_IotLocal_litters_camera["litters camera<br/>10.0.50.11"]
  n_IotLocal_LGwebOSTV["LGwebOSTV<br/>10.0.50.20"]
  n_IotLocal_denon["denon<br/>10.0.50.21"]
  n_IotLocal_Somfy_Box["Somfy Box<br/>10.0.50.30"]
  n_IotLocal_uzg_01["uzg-01<br/>10.0.50.40"]
  n_IotLocal_sma_inverter["sma-inverter<br/>10.0.50.41"]
end
style n_vlan_IotLocal stroke:#e16f24
style n_IotLocal_doorbell fill:#e16f24,stroke:#e16f24,color:#1f2328
style n_IotLocal_litters_camera fill:#e16f24,stroke:#e16f24,color:#1f2328
style n_IotLocal_LGwebOSTV fill:#e16f24,stroke:#e16f24,color:#1f2328
style n_IotLocal_denon fill:#e16f24,stroke:#e16f24,color:#1f2328
style n_IotLocal_Somfy_Box fill:#e16f24,stroke:#e16f24,color:#1f2328
style n_IotLocal_uzg_01 fill:#e16f24,stroke:#e16f24,color:#1f2328
style n_IotLocal_sma_inverter fill:#e16f24,stroke:#e16f24,color:#1f2328
subgraph n_vlan_IotInternet["IotInternet · VLAN 51 · 10.0.51.0/24"]
  direction TB
  n_IotInternet_coreelec["coreelec<br/>10.0.51.20"]
  n_IotInternet_shield["shield<br/>10.0.51.21"]
  n_IotInternet_roborock_vacuum_a38["roborock-vacuum-a38<br/>10.0.51.30"]
  n_IotInternet_dreame_vacuum_r2465a["dreame_vacuum_r2465a<br/>10.0.51.31"]
end
style n_vlan_IotInternet stroke:#bf8700
style n_IotInternet_coreelec fill:#bf8700,stroke:#bf8700,color:#1f2328
style n_IotInternet_shield fill:#bf8700,stroke:#bf8700,color:#1f2328
style n_IotInternet_roborock_vacuum_a38 fill:#bf8700,stroke:#bf8700,color:#1f2328
style n_IotInternet_dreame_vacuum_r2465a fill:#bf8700,stroke:#bf8700,color:#1f2328
subgraph n_vlan_Management["Management · VLAN 99 · 10.99.0.0/16"]
  direction TB
  n_Management_crs320["crs320<br/>10.99.0.2"]
  n_Management_capxr0["capxr0<br/>10.99.0.10"]
  n_Management_capxr1["capxr1<br/>10.99.0.11"]
  n_Management_vulkan["vulkan<br/>10.99.0.20"]
  n_Management_k3s_prd_0_pikvm["k3s-prd-0-pikvm<br/>10.99.40.40"]
  n_Management_k3s_prd_1_ipmi["k3s-prd-1-ipmi<br/>10.99.40.50"]
end
style n_vlan_Management stroke:#2da44e
style n_Management_crs320 fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_Management_capxr0 fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_Management_capxr1 fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_Management_vulkan fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_Management_k3s_prd_0_pikvm fill:#2da44e,stroke:#2da44e,color:#1f2328
style n_Management_k3s_prd_1_ipmi fill:#2da44e,stroke:#2da44e,color:#1f2328
subgraph n_vlan_Trusted["Trusted · VLAN 100 · 10.0.100.0/24"]
  direction TB
  n_Trusted_vulkan["vulkan<br/>10.0.100.20"]
  n_Trusted_fw13["fw13<br/>10.0.100.21"]
  n_Trusted_bazzite["bazzite<br/>10.0.100.50"]
end
style n_vlan_Trusted stroke:#339D9B
style n_Trusted_vulkan fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_Trusted_fw13 fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_Trusted_bazzite fill:#339D9B,stroke:#339D9B,color:#1f2328
subgraph n_vlan_Guest["Guest · VLAN 101 · 10.0.101.0/24"]
  direction TB
  n_Guest_mbp["mbp<br/>10.0.101.50"]
end
style n_vlan_Guest stroke:#218bff
style n_Guest_mbp fill:#218bff,stroke:#218bff,color:#1f2328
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
subgraph n_pool_prd["LoadBalancer pool · 10.0.42.0/24"]
  direction TB
  n_pool_prd_kube_api["kube-api<br/>10.0.42.1"]
  n_pool_prd_apps_gateway["apps-gateway<br/>10.0.42.2"]
  n_pool_prd_syslog["syslog<br/>10.0.42.3"]
  n_pool_prd_logs["logs<br/>10.0.42.4"]
  n_pool_prd_knot_resolver["knot-resolver<br/>10.0.42.5"]
  n_pool_prd_rex["rex<br/>10.0.42.6"]
end
n_cluster_prd -->|advertises| n_pool_prd
style n_pool_prd stroke:#339D9B
style n_pool_prd_kube_api fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_pool_prd_apps_gateway fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_pool_prd_syslog fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_pool_prd_logs fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_pool_prd_knot_resolver fill:#339D9B,stroke:#339D9B,color:#1f2328
style n_pool_prd_rex fill:#339D9B,stroke:#339D9B,color:#1f2328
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
c_capxr0["capxr0<br/>RouterOS access point"]
style c_capxr0 fill:#eaeef2,stroke:#424a53,stroke-width:2px,color:#424a53
c_capxr1["capxr1<br/>RouterOS access point"]
style c_capxr1 fill:#eaeef2,stroke:#424a53,stroke-width:2px,color:#424a53
c_crs320["crs320<br/>RouterOS switch"]
style c_crs320 fill:#eaeef2,stroke:#424a53,stroke-width:2px,color:#424a53
c_rb5009["rb5009<br/>RouterOS router"]
style c_rb5009 fill:#eaeef2,stroke:#424a53,stroke-width:2px,color:#424a53
c_vulkan["vulkan<br/>Trusted 10.0.100.20<br/>Management 10.99.0.20"]
style c_vulkan fill:#339D9B,stroke:#339D9B,color:#1f2328
c_doorbell["doorbell<br/>IotLocal 10.0.50.10"]
style c_doorbell fill:#e16f24,stroke:#e16f24,color:#1f2328
c_k3s_prd_1_ipmi["k3s-prd-1-ipmi<br/>Management 10.99.40.50"]
style c_k3s_prd_1_ipmi fill:#2da44e,stroke:#2da44e,color:#1f2328
c_k3s_prd_1["k3s-prd-1<br/>K3s 10.0.40.50"]
style c_k3s_prd_1 fill:#fa4549,stroke:#fa4549,color:#1f2328
c_k3s_prd_0["k3s-prd-0<br/>K3s 10.0.40.40"]
style c_k3s_prd_0 fill:#fa4549,stroke:#fa4549,color:#1f2328
c_uzg_01["uzg-01<br/>IotLocal 10.0.50.40"]
style c_uzg_01 fill:#e16f24,stroke:#e16f24,color:#1f2328
c_sma_inverter["sma-inverter<br/>IotLocal 10.0.50.41"]
style c_sma_inverter fill:#e16f24,stroke:#e16f24,color:#1f2328
c_internet((Internet))
c_LGwebOSTV["LGwebOSTV<br/>IotLocal 10.0.50.20"]
style c_LGwebOSTV fill:#e16f24,stroke:#e16f24,color:#1f2328
c_Somfy_Box["Somfy Box<br/>IotLocal 10.0.50.30"]
style c_Somfy_Box fill:#e16f24,stroke:#e16f24,color:#1f2328
c_bazzite["bazzite<br/>Trusted 10.0.100.50"]
style c_bazzite fill:#339D9B,stroke:#339D9B,color:#1f2328
c_coreelec["coreelec<br/>IotInternet 10.0.51.20"]
style c_coreelec fill:#bf8700,stroke:#bf8700,color:#1f2328
c_denon["denon<br/>IotLocal 10.0.50.21"]
style c_denon fill:#e16f24,stroke:#e16f24,color:#1f2328
c_dreame_vacuum_r2465a["dreame_vacuum_r2465a<br/>IotInternet 10.0.51.31"]
style c_dreame_vacuum_r2465a fill:#bf8700,stroke:#bf8700,color:#1f2328
c_fw13["fw13<br/>Trusted 10.0.100.21"]
style c_fw13 fill:#339D9B,stroke:#339D9B,color:#1f2328
c_litters_camera["litters camera<br/>IotLocal 10.0.50.11"]
style c_litters_camera fill:#e16f24,stroke:#e16f24,color:#1f2328
c_mbp["mbp<br/>Guest 10.0.101.50"]
style c_mbp fill:#218bff,stroke:#218bff,color:#1f2328
c_roborock_vacuum_a38["roborock-vacuum-a38<br/>IotInternet 10.0.51.30"]
style c_roborock_vacuum_a38 fill:#bf8700,stroke:#bf8700,color:#1f2328
c_shield["shield<br/>IotInternet 10.0.51.21"]
style c_shield fill:#bf8700,stroke:#bf8700,color:#1f2328
wifi(("Wi-Fi<br/>CAPsMAN on rb5009"))
style wifi fill:#eaeef2,stroke:#424a53,color:#424a53
c_crs320 ---|"ether1 · Trusted · Management tagged"| c_vulkan
c_crs320 ---|"ether10 · IotLocal"| c_doorbell
c_crs320 ---|"ether14 · Management"| c_k3s_prd_1_ipmi
c_crs320 ---|"sfp-sfpplus2 · K3s"| c_k3s_prd_1
c_rb5009 ---|"ether1 · K3s"| c_k3s_prd_0
c_rb5009 ---|"ether2 ↔ ether2 · Management"| c_crs320
c_rb5009 ---|"ether3 ↔ ether1 · all tagged"| c_capxr1
c_rb5009 ---|"ether4 ↔ ether1 · all tagged"| c_capxr0
c_rb5009 ---|"ether5 · IotLocal"| c_uzg_01
c_rb5009 ---|"ether6 · IotLocal"| c_sma_inverter
c_rb5009 ---|"ether8 · WAN"| c_internet
c_rb5009 ---|"sfp-sfpplus1 ↔ sfp-sfpplus4 · all tagged"| c_crs320
c_capxr0 -.- wifi
c_capxr1 -.- wifi
wifi -.-|IotLocal| c_LGwebOSTV
wifi -.-|IotLocal| c_Somfy_Box
wifi -.-|Trusted| c_bazzite
wifi -.-|IotInternet| c_coreelec
wifi -.-|IotLocal| c_denon
wifi -.-|IotInternet| c_dreame_vacuum_r2465a
wifi -.-|Trusted| c_fw13
wifi -.-|IotLocal| c_litters_camera
wifi -.-|Guest| c_mbp
wifi -.-|IotInternet| c_roborock_vacuum_a38
wifi -.-|IotInternet| c_shield
linkStyle 0 stroke:#424a53,stroke-width:2px
linkStyle 1 stroke:#e16f24,stroke-width:2px
linkStyle 2 stroke:#2da44e,stroke-width:2px
linkStyle 3 stroke:#fa4549,stroke-width:2px
linkStyle 4 stroke:#fa4549,stroke-width:2px
linkStyle 5 stroke:#2da44e,stroke-width:2px
linkStyle 6 stroke:#424a53,stroke-width:2px
linkStyle 7 stroke:#424a53,stroke-width:2px
linkStyle 8 stroke:#e16f24,stroke-width:2px
linkStyle 9 stroke:#e16f24,stroke-width:2px
linkStyle 10 stroke:#424a53,stroke-width:2px
linkStyle 11 stroke:#424a53,stroke-width:2px
linkStyle 12 stroke:#424a53,stroke-width:2px
linkStyle 13 stroke:#424a53,stroke-width:2px
linkStyle 14 stroke:#e16f24,stroke-width:2px
linkStyle 15 stroke:#e16f24,stroke-width:2px
linkStyle 16 stroke:#339D9B,stroke-width:2px
linkStyle 17 stroke:#bf8700,stroke-width:2px
linkStyle 18 stroke:#e16f24,stroke-width:2px
linkStyle 19 stroke:#bf8700,stroke-width:2px
linkStyle 20 stroke:#339D9B,stroke-width:2px
linkStyle 21 stroke:#e16f24,stroke-width:2px
linkStyle 22 stroke:#218bff,stroke-width:2px
linkStyle 23 stroke:#bf8700,stroke-width:2px
linkStyle 24 stroke:#bf8700,stroke-width:2px
```

## VLANs

| Network | VLAN | CIDR | Gateway | Domain | Internet | MTU |
| --- | --- | --- | --- | --- | --- | --- |
| K3s | 40 | 10.0.40.0/24 | 10.0.40.1 | k3s.home.kidibox.net | yes | default |
| IotLocal | 50 | 10.0.50.0/24 | 10.0.50.1 | iot-local.home.kidibox.net | no | default |
| IotInternet | 51 | 10.0.51.0/24 | 10.0.51.1 | iot-internet.home.kidibox.net | yes | default |
| Management | 99 | 10.99.0.0/16 | 10.99.0.1 | mgmt.home.kidibox.net | yes | default |
| Trusted | 100 | 10.0.100.0/24 | 10.0.100.1 | lan.home.kidibox.net | yes | default |
| Guest | 101 | 10.0.101.0/24 | 10.0.101.1 | iot.home.kidibox.net | yes | default |

## Cluster networks

| Cluster | Network | CIDR | Purpose | Pinned addresses |
| --- | --- | --- | --- | --- |
| prd | loadBalancer | 10.0.42.0/24 | Cilium BGP-advertised LoadBalancer IP pool | apps-gateway 10.0.42.2, knot-resolver 10.0.42.5, kube-api 10.0.42.1, logs 10.0.42.4, rex 10.0.42.6, syslog 10.0.42.3 |
| prd | pods | 172.40.0.0/16 | k3s pod overlay network | — |
| prd | services | 172.42.0.0/16 | k3s service overlay network | coredns 172.42.0.10, vlsingle-hosts 172.42.0.12 |

## Switch ports

### capxr0

| Port | Connected to | Untagged | Tagged | Interface lists |
| --- | --- | --- | --- | --- |
| `ether1` | uplink to rb5009 | — | K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |

### capxr1

| Port | Connected to | Untagged | Tagged | Interface lists |
| --- | --- | --- | --- | --- |
| `ether1` | uplink to rb5009 | — | K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |

### crs320

| Port | Connected to | Untagged | Tagged | Interface lists |
| --- | --- | --- | --- | --- |
| `ether1` | vulkan | Trusted (100) | Management (99) | — |
| `ether2` | rb5009 | Management (99) | — | — |
| `ether10` | doorbell | IotLocal (50) | — | — |
| `ether11` | petdoor | IotInternet (51) | — | — |
| `ether14` | k3s-prd-1-ipmi | Management (99) | — | — |
| `ether16` | k3s-prd-0-kvm | Management (99) | — | — |
| `ether17` | oob | — | — | MANAGEMENT |
| `sfp-sfpplus1` | spare | — | K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |
| `sfp-sfpplus2` | k3s-prd-1 | K3s (40) | — | — |
| `sfp-sfpplus4` | uplink to rb5009 | — | K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |

### rb5009

| Port | Connected to | Untagged | Tagged | Interface lists |
| --- | --- | --- | --- | --- |
| `ether1` | k3s-prd-0 | K3s (40) | — | — |
| `ether2` | switch | Management (99) | — | — |
| `ether3` | capxr1 | — | K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |
| `ether4` | capxr0 | — | K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |
| `ether5` | uzg-01 | IotLocal (50) | — | — |
| `ether6` | sma-inverter | IotLocal (50) | — | — |
| `ether7` | oob | — | — | MANAGEMENT |
| `ether8` | wan | — | — | WAN |
| `sfp-sfpplus1` | uplink to crs320 | — | K3s (40), IotLocal (50), IotInternet (51), Management (99), Trusted (100), Guest (101) | — |

