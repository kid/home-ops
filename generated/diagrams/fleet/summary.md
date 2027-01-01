# Fleet Summary

## Topology

- **4** hosts, **1** users
- Scope chain: flake → flake-system; flake → fleet → cluster; flake → fleet → host → user; flake → fleet → network; flake → fleet → routerosDevice; flake → fleet → tofuStack
- Trace entries: 469

## Aspects by Host

| Host | Aspect Count | Aspects |
| ------ | -------------- | --------- |
| fw13 | 3 | fw13, host/resolve(xremap), hostname/os |
| k3s-prd-0 | 1 | k3s-prd-0 |
| k3s-prd-1 | 1 | k3s-prd-1 |
| vulkan | 3 | host/resolve(xremap), hostname/os, vulkan |

## Pipes

| Pipe | Scope Boundary | Producers | Collectors |
| ------ | ---------------- | ----------- | ------------ |
| os | fleet: fleet | fw13, vulkan |  |
| persist | fleet: fleet | fw13, k3s-prd-0, k3s-prd-1, vulkan |  |
| datasets | fleet: fleet | k3s-prd-0, k3s-prd-1 |  |
| firewall-ports | fleet: fleet | k3s-prd-0 |  |
| k3s-nodes | fleet: fleet | k3s-prd-0, k3s-prd-1 |  |

## Policies

| Policy | Fires at |
| -------- | ---------- |
| flake-to-systems | flake |
| to-fleet | flake |
| apps-to-flake | flake-system |
| checks-to-flake | flake-system |
| devShells-to-flake | flake-system |
| legacyPackages-to-flake | flake-system |
| packages-to-flake | flake-system |
| fleet-to-clusters | fleet |
| fleet-to-hosts | fleet |
| fleet-to-networks | fleet |
| fleet-to-routeros-devices | fleet |
| fleet-to-tofu-stacks | fleet |
| cluster-collect-firewall-ports | cluster |
| cluster-collect-k3s-nodes | cluster |
| cluster-to-nixidy | cluster |
| cluster-to-tofu | cluster |
| acl-users | host |
| mutual-provider/transition-default | host |
| os-to-host | host |
| user-aspects(all)/transition-default | host |
| user-aspects-accept(all) | host |
| hm-user-detect | user |
| host-aspects-project | user |
| user-shell-host/zsh | user |
| user-to-host | user |
| host-collect-app-datasets | host |
| host-collect-k3s-nodes | host |
| routeros-device-collect-firewall | routerosDevice |
| routeros-device-to-tofu | routerosDevice |
| tofu-stack-to-tofu | tofuStack |