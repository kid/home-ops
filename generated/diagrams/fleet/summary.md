# Fleet Summary

## Topology

- **0** environments, **5** hosts, **1** users
- Scope chain: flake → flake-system; flake → fleet → cluster; flake → fleet → host → user; flake → fleet → network; flake → fleet → routerosDevice; flake → fleet → tofuStack
- Trace entries: 457

## Environments

| Environment | Hosts | Host Count | Users |
| ------------- | ------- | ------------ | ------- |

## Aspects by Host

| Host | Aspect Count | Aspects |
| ------ | -------------- | --------- |
| fw13 | 7 | base, fw13, host/resolve(xremap), hostname/os, impermanence, stylix, workstation |
| k3s-prd-0 | 5 | base, impermanence, k3s-prd-0, power-saving, server |
| node1 | 5 | base, impermanence, node1, power-saving, server |
| test-vm | 4 | base, impermanence, server, test-vm |
| vulkan | 7 | base, host/resolve(xremap), hostname/os, impermanence, stylix, vulkan, workstation |

## Pipes

| Pipe | Scope Boundary | Producers | Collectors |
| ------ | ---------------- | ----------- | ------------ |
| os | fleet: fleet | fw13, vulkan |  |
| persist | fleet: fleet | fw13, k3s-prd-0, node1, test-vm, vulkan |  |
| datasets | fleet: fleet | k3s-prd-0, test-vm |  |
| firewall-ports | fleet: fleet | k3s-prd-0 |  |
| k3s-nodes | fleet: fleet | k3s-prd-0, test-vm |  |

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
| host-collect-app-datasets | host |
| host-collect-k3s-nodes | host |
| mutual-provider/transition-default | host |
| os-to-host | host |
| user-aspects(all)/transition-default | host |
| user-aspects-accept(all) | host |
| hm-user-detect | user |
| host-aspects-project | user |
| user-shell-host/zsh | user |
| user-to-host | user |
| routeros-device-collect-firewall | routerosDevice |
| routeros-device-to-tofu | routerosDevice |
| tofu-stack-to-tofu | tofuStack |