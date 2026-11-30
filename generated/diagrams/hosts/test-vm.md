# host: test-vm

## Aspects

Every aspect that reaches test-vm, by scope. Dashed `-x` edges are
exclusions and `replaced` edges substitutions. Hexagons are
parametric aspects, trapezoids sub-aspects reached through
`provides`, and loose nodes the policies that fired in each scope.

```mermaid
graph TD
  test_vm([test-vm]):::root

  subgraph ctx_host_test_vm["host: test-vm"]
  base["base"]:::base_c
  disk__zfs__collect[/"zfs/collect"\]:::disk__zfs__collect_c
  impermanence__collect[/"impermanence/collect"\]:::impermanence__collect_c
  k3s__containerd[/"k3s/containerd"\]:::k3s__containerd_c
  k3s__cordon_on_shutdown[/"k3s/cordon-on-shutdown"\]:::k3s__cordon_on_shutdown_c
  k3s__disk_power_mode[/"k3s/disk-power-mode"\]:::k3s__disk_power_mode_c
  host_collect_app_datasets["host-collect-app-datasets"]:::host_collect_app_datasets_c
  host_collect_k3s_nodes["host-collect-k3s-nodes"]:::host_collect_k3s_nodes_c
  impermanence["impermanence"]:::impermanence_c
  insecure_predicate["insecure-predicate"]:::insecure_predicate_c
  k3s__journald_upload[/"k3s/journald-upload"\]:::k3s__journald_upload_c
  mutual_provider__transition_default["mutual-provider/transition-default"]:::mutual_provider__transition_default_c
  base__network[/"base/network"\]:::base__network_c
  k3s__node_base[/"k3s/node-base"\]:::k3s__node_base_c
  unfree_predicate__os{{"unfree-predicate/os"}}:::unfree_predicate__os_c
  insecure_predicate__os{{"insecure-predicate/os"}}:::insecure_predicate__os_c
  os_to_host["os-to-host"]:::os_to_host_c
  impermanence__rollback_btrfs[/"impermanence/rollback-btrfs"\]:::impermanence__rollback_btrfs_c
  impermanence__rollback_zfs[/"impermanence/rollback-zfs"\]:::impermanence__rollback_zfs_c
  server["server"]:::server_c
  profiles__server[/"profiles/server"\]:::profiles__server_c
  k3s__server[/"k3s/server"\]:::k3s__server_c
  unfree_predicate["unfree-predicate"]:::unfree_predicate_c
  den__batteries__user_aspects_all_[/"batteries/user-aspects(all)"\]:::den__batteries__user_aspects_all__c
  user_aspects_all___transition_default["user-aspects(all)/transition-default"]:::user_aspects_all___transition_default_c
  user_aspects_accept_all_["user-aspects-accept(all)"]:::user_aspects_accept_all__c
  disk__zfs[/"disk/zfs"\]:::disk__zfs_c
  disk__zfs --> disk__zfs__collect
  impermanence --> impermanence__collect
  impermanence --> impermanence__rollback_btrfs
  impermanence --> impermanence__rollback_zfs
  insecure_predicate --> insecure_predicate__os
  k3s__node_base --> k3s__cordon_on_shutdown
  k3s__node_base --> k3s__disk_power_mode
  k3s__node_base --> k3s__journald_upload
  k3s__server --> k3s__containerd
  k3s__server --> k3s__node_base
  profiles__server --> base
  profiles__server --> base__network
  profiles__server --> server
  test_vm --> impermanence
  test_vm --> profiles__server
  test_vm --> k3s__server
  test_vm --> disk__zfs
  unfree_predicate --> unfree_predicate__os
  end


  classDef root fill:#218bff,stroke:#218bff,color:#1f2328,font-weight:bold
  classDef base_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef disk__zfs__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef k3s__containerd_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__cordon_on_shutdown_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef disk_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef k3s__disk_power_mode_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef host_collect_app_datasets_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef host_collect_k3s_nodes_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef impermanence_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef insecure_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__journald_upload_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef mutual_provider__transition_default_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef base__network_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__node_base_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef unfree_predicate__os_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px
  classDef insecure_predicate__os_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px
  classDef os_to_host_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef profiles_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef impermanence__rollback_btrfs_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__rollback_zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef server_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef profiles__server_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef k3s__server_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef test_vm_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef unfree_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef den__batteries__user_aspects_all__c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef user_aspects_all___transition_default_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef user_aspects_accept_all__c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef disk__zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
style ctx_host_test_vm fill:#d0d7de,stroke:#8c959f,stroke-width:2px
```

## `nixos` content

The aspects whose `nixos` content reached test-vm, plus the chain of
includes above each one: follow the arrows back from a node to find
where a module came from. Dotted `provides` edges point from a parent
aspect to the sub-aspect taken from it.

```mermaid
graph TD
  test_vm([test-vm]):::root

  subgraph ctx_host_test_vm["host: test-vm"]
  base["base"]:::base_c
  disk__zfs__collect[/"zfs/collect"\]:::disk__zfs__collect_c
  impermanence__collect[/"impermanence/collect"\]:::impermanence__collect_c
  k3s__containerd[/"k3s/containerd"\]:::k3s__containerd_c
  k3s__cordon_on_shutdown[/"k3s/cordon-on-shutdown"\]:::k3s__cordon_on_shutdown_c
  k3s__disk_power_mode[/"k3s/disk-power-mode"\]:::k3s__disk_power_mode_c
  impermanence["impermanence"]:::impermanence_c
  insecure_predicate["insecure-predicate"]:::insecure_predicate_c
  k3s__journald_upload[/"k3s/journald-upload"\]:::k3s__journald_upload_c
  base__network[/"base/network"\]:::base__network_c
  k3s__node_base[/"k3s/node-base"\]:::k3s__node_base_c
  unfree_predicate__os{{"unfree-predicate/os"}}:::unfree_predicate__os_c
  insecure_predicate__os{{"insecure-predicate/os"}}:::insecure_predicate__os_c
  impermanence__rollback_btrfs[/"impermanence/rollback-btrfs"\]:::impermanence__rollback_btrfs_c
  impermanence__rollback_zfs[/"impermanence/rollback-zfs"\]:::impermanence__rollback_zfs_c
  server["server"]:::server_c
  profiles__server[/"profiles/server"\]:::profiles__server_c
  k3s__server[/"k3s/server"\]:::k3s__server_c
  unfree_predicate["unfree-predicate"]:::unfree_predicate_c
  disk__zfs[/"disk/zfs"\]:::disk__zfs_c
  disk__zfs --> disk__zfs__collect
  impermanence --> impermanence__collect
  impermanence --> impermanence__rollback_btrfs
  impermanence --> impermanence__rollback_zfs
  insecure_predicate --> insecure_predicate__os
  k3s__node_base --> k3s__cordon_on_shutdown
  k3s__node_base --> k3s__disk_power_mode
  k3s__node_base --> k3s__journald_upload
  k3s__server --> k3s__containerd
  k3s__server --> k3s__node_base
  profiles__server --> base
  profiles__server --> base__network
  profiles__server --> server
  test_vm --> impermanence
  test_vm --> profiles__server
  test_vm --> k3s__server
  test_vm --> disk__zfs
  unfree_predicate --> unfree_predicate__os
  base -.->|provides| base__network
  end


  classDef root fill:#218bff,stroke:#218bff,color:#1f2328,font-weight:bold
  classDef base_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef disk__zfs__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef k3s__containerd_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__cordon_on_shutdown_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef disk_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef k3s__disk_power_mode_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef impermanence_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef insecure_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__journald_upload_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef base__network_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__node_base_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef unfree_predicate__os_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px
  classDef insecure_predicate__os_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px
  classDef profiles_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef impermanence__rollback_btrfs_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__rollback_zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef server_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef profiles__server_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef k3s__server_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef test_vm_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef unfree_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef disk__zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
style ctx_host_test_vm fill:#d0d7de,stroke:#8c959f,stroke-width:2px
```
