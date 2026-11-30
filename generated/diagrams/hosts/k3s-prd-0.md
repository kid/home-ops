# host: k3s-prd-0

## Aspects

Every aspect that reaches k3s-prd-0, by scope. Dashed `-x` edges are
exclusions and `replaced` edges substitutions. Hexagons are
parametric aspects, trapezoids sub-aspects reached through
`provides`, and loose nodes the policies that fired in each scope.

```mermaid
graph TD
  k3s_prd_0([k3s-prd-0]):::root

  subgraph ctx_user_kid["user: kid"]
  user___policy_hm_user_detect_[/"user/<policy:hm-user-detect>"\]:::user___policy_hm_user_detect__c
  shell__atuin[/"shell/atuin"\]:::shell__atuin_c
  profiles__cli[/"profiles/cli"\]:::profiles__cli_c
  users__define[/"users/define"\]:::users__define_c
  shell__fzf[/"shell/fzf"\]:::shell__fzf_c
  apps__git[/"apps/git"\]:::apps__git_c
  users__hm_defaults[/"users/hm-defaults"\]:::users__hm_defaults_c
  hm_user_detect["hm-user-detect"]:::hm_user_detect_c
  den__batteries__host_aspects[/"batteries/host-aspects"\]:::den__batteries__host_aspects_c
  host_aspects_project["host-aspects-project"]:::host_aspects_project_c
  kid{{"kid"}}:::kid_c
  os_to_host_user_kid["os-to-host"]:::os_to_host_user_kid_c
  users__privileged[/"users/privileged"\]:::users__privileged_c
  shell["shell"]:::shell_c
  users__ssh_keys[/"users/ssh-keys"\]:::users__ssh_keys_c
  den__batteries__user_shell_zsh_[/"batteries/user-shell(zsh)"\]:::den__batteries__user_shell_zsh__c
  user_shell_host__zsh["user-shell-host/zsh"]:::user_shell_host__zsh_c
  user_shell__kid_fw13{{"user-shell/kid@fw13"}}:::user_shell__kid_fw13_c
  user_shell__kid_k3s_prd_0{{"user-shell/kid@k3s-prd-0"}}:::user_shell__kid_k3s_prd_0_c
  user_shell__kid_node1{{"user-shell/kid@node1"}}:::user_shell__kid_node1_c
  user_shell__kid_vulkan{{"user-shell/kid@vulkan"}}:::user_shell__kid_vulkan_c
  user_to_host["user-to-host"]:::user_to_host_c
  users_define__kid_fw13{{"users.define/kid@fw13"}}:::users_define__kid_fw13_c
  users_define__kid_k3s_prd_0{{"users.define/kid@k3s-prd-0"}}:::users_define__kid_k3s_prd_0_c
  users_define__kid_node1{{"users.define/kid@node1"}}:::users_define__kid_node1_c
  users_define__kid_vulkan{{"users.define/kid@vulkan"}}:::users_define__kid_vulkan_c
  users_privileged__kid_fw13{{"users.privileged/kid@fw13"}}:::users_privileged__kid_fw13_c
  users_privileged__kid_k3s_prd_0{{"users.privileged/kid@k3s-prd-0"}}:::users_privileged__kid_k3s_prd_0_c
  users_privileged__kid_node1{{"users.privileged/kid@node1"}}:::users_privileged__kid_node1_c
  users_privileged__kid_vulkan{{"users.privileged/kid@vulkan"}}:::users_privileged__kid_vulkan_c
  users_ssh_keys__kid_fw13{{"users.ssh-keys/kid@fw13"}}:::users_ssh_keys__kid_fw13_c
  users_ssh_keys__kid_k3s_prd_0{{"users.ssh-keys/kid@k3s-prd-0"}}:::users_ssh_keys__kid_k3s_prd_0_c
  users_ssh_keys__kid_node1{{"users.ssh-keys/kid@node1"}}:::users_ssh_keys__kid_node1_c
  users_ssh_keys__kid_vulkan{{"users.ssh-keys/kid@vulkan"}}:::users_ssh_keys__kid_vulkan_c
  shell__zsh[/"shell/zsh"\]:::shell__zsh_c
  den__batteries__user_shell_zsh_ --> user_shell__kid_fw13
  den__batteries__user_shell_zsh_ --> user_shell__kid_k3s_prd_0
  den__batteries__user_shell_zsh_ --> user_shell__kid_node1
  den__batteries__user_shell_zsh_ --> user_shell__kid_vulkan
  kid --> profiles__cli
  kid --> users__hm_defaults
  kid --> den__batteries__host_aspects
  kid --> users__privileged
  profiles__cli --> shell__atuin
  profiles__cli --> apps__git
  profiles__cli --> den__batteries__user_shell_zsh_
  profiles__cli --> shell__zsh
  shell --> shell__fzf
  shell__zsh --> shell
  users__define --> users_define__kid_fw13
  users__define --> users_define__kid_k3s_prd_0
  users__define --> users_define__kid_node1
  users__define --> users_define__kid_vulkan
  users__privileged --> users_privileged__kid_fw13
  users__privileged --> users_privileged__kid_k3s_prd_0
  users__privileged --> users_privileged__kid_node1
  users__privileged --> users_privileged__kid_vulkan
  users__ssh_keys --> users_ssh_keys__kid_fw13
  users__ssh_keys --> users_ssh_keys__kid_k3s_prd_0
  users__ssh_keys --> users_ssh_keys__kid_node1
  users__ssh_keys --> users_ssh_keys__kid_vulkan
  end
  subgraph ctx_host_k3s_prd_0["host: k3s-prd-0"]
  acl_users["acl-users"]:::acl_users_c
  base["base"]:::base_c
  k3s__bootstrap[/"k3s/bootstrap"\]:::k3s__bootstrap_c
  k3s__cilium[/"k3s/cilium"\]:::k3s__cilium_c
  k3s__cluster_ca[/"k3s/cluster-ca"\]:::k3s__cluster_ca_c
  disk__zfs__collect[/"zfs/collect"\]:::disk__zfs__collect_c
  impermanence__collect[/"impermanence/collect"\]:::impermanence__collect_c
  k3s__containerd[/"k3s/containerd"\]:::k3s__containerd_c
  k3s__cordon_on_shutdown[/"k3s/cordon-on-shutdown"\]:::k3s__cordon_on_shutdown_c
  k3s__disk_power_mode[/"k3s/disk-power-mode"\]:::k3s__disk_power_mode_c
  k3s__egress_gateway[/"k3s/egress-gateway"\]:::k3s__egress_gateway_c
  k3s__external_secrets[/"k3s/external-secrets"\]:::k3s__external_secrets_c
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
  os_to_host_host_k3s_prd_0["os-to-host"]:::os_to_host_host_k3s_prd_0_c
  power_saving["power-saving"]:::power_saving_c
  impermanence__rollback_btrfs[/"impermanence/rollback-btrfs"\]:::impermanence__rollback_btrfs_c
  impermanence__rollback_zfs[/"impermanence/rollback-zfs"\]:::impermanence__rollback_zfs_c
  server["server"]:::server_c
  profiles__server[/"profiles/server"\]:::profiles__server_c
  k3s__server[/"k3s/server"\]:::k3s__server_c
  k3s__token[/"k3s/token"\]:::k3s__token_c
  unfree_predicate["unfree-predicate"]:::unfree_predicate_c
  unfree_predicate__user{{"unfree-predicate/user"}}:::unfree_predicate__user_c
  insecure_predicate__user{{"insecure-predicate/user"}}:::insecure_predicate__user_c
  den__batteries__user_aspects_all_[/"batteries/user-aspects(all)"\]:::den__batteries__user_aspects_all__c
  user_aspects_all___transition_default["user-aspects(all)/transition-default"]:::user_aspects_all___transition_default_c
  user_aspects_accept_all_["user-aspects-accept(all)"]:::user_aspects_accept_all__c
  disk__zfs[/"disk/zfs"\]:::disk__zfs_c
  k3s__zfs_localpv_node[/"k3s/zfs-localpv-node"\]:::k3s__zfs_localpv_node_c
  disk__zfs --> disk__zfs__collect
  impermanence --> impermanence__collect
  impermanence --> impermanence__rollback_btrfs
  impermanence --> impermanence__rollback_zfs
  insecure_predicate --> insecure_predicate__os
  insecure_predicate --> insecure_predicate__user
  k3s_prd_0 --> k3s__bootstrap
  k3s_prd_0 --> k3s__cilium
  k3s_prd_0 --> k3s__external_secrets
  k3s_prd_0 --> impermanence
  k3s_prd_0 --> power_saving
  k3s_prd_0 --> profiles__server
  k3s_prd_0 --> k3s__server
  k3s_prd_0 --> k3s__token
  k3s_prd_0 --> disk__zfs
  k3s_prd_0 --> k3s__zfs_localpv_node
  k3s__bootstrap --> k3s__cluster_ca
  k3s__cilium --> k3s__egress_gateway
  k3s__node_base --> k3s__cordon_on_shutdown
  k3s__node_base --> k3s__disk_power_mode
  k3s__node_base --> k3s__journald_upload
  k3s__server --> k3s__containerd
  k3s__server --> k3s__node_base
  profiles__server --> base
  profiles__server --> base__network
  profiles__server --> server
  unfree_predicate --> unfree_predicate__os
  unfree_predicate --> unfree_predicate__user
  end


  classDef root fill:#218bff,stroke:#218bff,color:#1f2328,font-weight:bold
  classDef user___policy_hm_user_detect__c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef acl_users_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef apps_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef shell__atuin_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef base_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__bootstrap_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__cilium_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef profiles__cli_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef k3s__cluster_ca_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef disk__zfs__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef k3s__containerd_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__cordon_on_shutdown_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef users__define_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef disk_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef k3s__disk_power_mode_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__egress_gateway_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__external_secrets_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef shell__fzf_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef apps__git_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef users__hm_defaults_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef hm_user_detect_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef den__batteries__host_aspects_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef host_aspects_project_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef host_collect_app_datasets_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef host_collect_k3s_nodes_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef impermanence_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef insecure_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__journald_upload_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef k3s_prd_0_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kid_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef mutual_provider__transition_default_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef base__network_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__node_base_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef unfree_predicate__os_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px
  classDef insecure_predicate__os_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px
  classDef os_to_host_user_kid_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef os_to_host_host_k3s_prd_0_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef power_saving_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef users__privileged_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef profiles_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef impermanence__rollback_btrfs_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__rollback_zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef server_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef profiles__server_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef k3s__server_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef shell_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef users__ssh_keys_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef k3s__token_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef unfree_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef unfree_predicate__user_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef insecure_predicate__user_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef den__batteries__user_aspects_all__c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef user_aspects_all___transition_default_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef user_aspects_accept_all__c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef den__batteries__user_shell_zsh__c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef user_shell_host__zsh_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef user_shell__kid_fw13_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef user_shell__kid_k3s_prd_0_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef user_shell__kid_node1_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef user_shell__kid_vulkan_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef user_to_host_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef users_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef users_define__kid_fw13_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_define__kid_k3s_prd_0_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_define__kid_node1_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_define__kid_vulkan_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px
  classDef users_privileged__kid_fw13_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:2px
  classDef users_privileged__kid_k3s_prd_0_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px
  classDef users_privileged__kid_node1_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_privileged__kid_vulkan_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:2px
  classDef users_ssh_keys__kid_fw13_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_ssh_keys__kid_k3s_prd_0_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_ssh_keys__kid_node1_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:2px
  classDef users_ssh_keys__kid_vulkan_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef disk__zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__zfs_localpv_node_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef shell__zsh_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
style ctx_user_kid fill:#d0d7de,stroke:#8c959f,stroke-width:2px
style ctx_host_k3s_prd_0 fill:#d0d7de,stroke:#8c959f,stroke-width:2px
```

## `nixos` content

The aspects whose `nixos` content reached k3s-prd-0, plus the chain of
includes above each one: follow the arrows back from a node to find
where a module came from. Dotted `provides` edges point from a parent
aspect to the sub-aspect taken from it.

```mermaid
graph TD
  k3s_prd_0([k3s-prd-0]):::root

  subgraph ctx_user_kid["user: kid"]
  users__define[/"users/define"\]:::users__define_c
  kid{{"kid"}}:::kid_c
  users__privileged[/"users/privileged"\]:::users__privileged_c
  users__ssh_keys[/"users/ssh-keys"\]:::users__ssh_keys_c
  users_define__kid_fw13{{"users.define/kid@fw13"}}:::users_define__kid_fw13_c
  users_define__kid_k3s_prd_0{{"users.define/kid@k3s-prd-0"}}:::users_define__kid_k3s_prd_0_c
  users_define__kid_node1{{"users.define/kid@node1"}}:::users_define__kid_node1_c
  users_define__kid_vulkan{{"users.define/kid@vulkan"}}:::users_define__kid_vulkan_c
  users_privileged__kid_fw13{{"users.privileged/kid@fw13"}}:::users_privileged__kid_fw13_c
  users_privileged__kid_k3s_prd_0{{"users.privileged/kid@k3s-prd-0"}}:::users_privileged__kid_k3s_prd_0_c
  users_privileged__kid_node1{{"users.privileged/kid@node1"}}:::users_privileged__kid_node1_c
  users_privileged__kid_vulkan{{"users.privileged/kid@vulkan"}}:::users_privileged__kid_vulkan_c
  users_ssh_keys__kid_fw13{{"users.ssh-keys/kid@fw13"}}:::users_ssh_keys__kid_fw13_c
  users_ssh_keys__kid_k3s_prd_0{{"users.ssh-keys/kid@k3s-prd-0"}}:::users_ssh_keys__kid_k3s_prd_0_c
  users_ssh_keys__kid_node1{{"users.ssh-keys/kid@node1"}}:::users_ssh_keys__kid_node1_c
  users_ssh_keys__kid_vulkan{{"users.ssh-keys/kid@vulkan"}}:::users_ssh_keys__kid_vulkan_c
  kid --> users__privileged
  users__define --> users_define__kid_fw13
  users__define --> users_define__kid_k3s_prd_0
  users__define --> users_define__kid_node1
  users__define --> users_define__kid_vulkan
  users__privileged --> users_privileged__kid_fw13
  users__privileged --> users_privileged__kid_k3s_prd_0
  users__privileged --> users_privileged__kid_node1
  users__privileged --> users_privileged__kid_vulkan
  users__ssh_keys --> users_ssh_keys__kid_fw13
  users__ssh_keys --> users_ssh_keys__kid_k3s_prd_0
  users__ssh_keys --> users_ssh_keys__kid_node1
  users__ssh_keys --> users_ssh_keys__kid_vulkan
  end
  subgraph ctx_host_k3s_prd_0["host: k3s-prd-0"]
  base["base"]:::base_c
  k3s__bootstrap[/"k3s/bootstrap"\]:::k3s__bootstrap_c
  k3s__cilium[/"k3s/cilium"\]:::k3s__cilium_c
  k3s__cluster_ca[/"k3s/cluster-ca"\]:::k3s__cluster_ca_c
  disk__zfs__collect[/"zfs/collect"\]:::disk__zfs__collect_c
  impermanence__collect[/"impermanence/collect"\]:::impermanence__collect_c
  k3s__containerd[/"k3s/containerd"\]:::k3s__containerd_c
  k3s__cordon_on_shutdown[/"k3s/cordon-on-shutdown"\]:::k3s__cordon_on_shutdown_c
  k3s__disk_power_mode[/"k3s/disk-power-mode"\]:::k3s__disk_power_mode_c
  k3s__egress_gateway[/"k3s/egress-gateway"\]:::k3s__egress_gateway_c
  k3s__external_secrets[/"k3s/external-secrets"\]:::k3s__external_secrets_c
  impermanence["impermanence"]:::impermanence_c
  insecure_predicate["insecure-predicate"]:::insecure_predicate_c
  k3s__journald_upload[/"k3s/journald-upload"\]:::k3s__journald_upload_c
  base__network[/"base/network"\]:::base__network_c
  k3s__node_base[/"k3s/node-base"\]:::k3s__node_base_c
  unfree_predicate__os{{"unfree-predicate/os"}}:::unfree_predicate__os_c
  insecure_predicate__os{{"insecure-predicate/os"}}:::insecure_predicate__os_c
  power_saving["power-saving"]:::power_saving_c
  impermanence__rollback_btrfs[/"impermanence/rollback-btrfs"\]:::impermanence__rollback_btrfs_c
  impermanence__rollback_zfs[/"impermanence/rollback-zfs"\]:::impermanence__rollback_zfs_c
  server["server"]:::server_c
  profiles__server[/"profiles/server"\]:::profiles__server_c
  k3s__server[/"k3s/server"\]:::k3s__server_c
  k3s__token[/"k3s/token"\]:::k3s__token_c
  unfree_predicate["unfree-predicate"]:::unfree_predicate_c
  disk__zfs[/"disk/zfs"\]:::disk__zfs_c
  k3s__zfs_localpv_node[/"k3s/zfs-localpv-node"\]:::k3s__zfs_localpv_node_c
  disk__zfs --> disk__zfs__collect
  impermanence --> impermanence__collect
  impermanence --> impermanence__rollback_btrfs
  impermanence --> impermanence__rollback_zfs
  insecure_predicate --> insecure_predicate__os
  k3s_prd_0 --> k3s__bootstrap
  k3s_prd_0 --> k3s__cilium
  k3s_prd_0 --> k3s__external_secrets
  k3s_prd_0 --> impermanence
  k3s_prd_0 --> power_saving
  k3s_prd_0 --> profiles__server
  k3s_prd_0 --> k3s__server
  k3s_prd_0 --> k3s__token
  k3s_prd_0 --> disk__zfs
  k3s_prd_0 --> k3s__zfs_localpv_node
  k3s__bootstrap --> k3s__cluster_ca
  k3s__cilium --> k3s__egress_gateway
  k3s__node_base --> k3s__cordon_on_shutdown
  k3s__node_base --> k3s__disk_power_mode
  k3s__node_base --> k3s__journald_upload
  k3s__server --> k3s__containerd
  k3s__server --> k3s__node_base
  profiles__server --> base
  profiles__server --> base__network
  profiles__server --> server
  unfree_predicate --> unfree_predicate__os
  base -.->|provides| base__network
  end


  classDef root fill:#218bff,stroke:#218bff,color:#1f2328,font-weight:bold
  classDef base_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__bootstrap_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__cilium_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__cluster_ca_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef disk__zfs__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef k3s__containerd_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__cordon_on_shutdown_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef users__define_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef disk_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef k3s__disk_power_mode_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__egress_gateway_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__external_secrets_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef impermanence_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef insecure_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__journald_upload_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef k3s_prd_0_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef kid_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef base__network_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef k3s__node_base_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef unfree_predicate__os_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px
  classDef insecure_predicate__os_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px
  classDef power_saving_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef users__privileged_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef profiles_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef impermanence__rollback_btrfs_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__rollback_zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef server_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef profiles__server_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef k3s__server_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef users__ssh_keys_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef k3s__token_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef unfree_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef users_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef users_define__kid_fw13_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_define__kid_k3s_prd_0_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_define__kid_node1_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_define__kid_vulkan_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px
  classDef users_privileged__kid_fw13_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:2px
  classDef users_privileged__kid_k3s_prd_0_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px
  classDef users_privileged__kid_node1_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_privileged__kid_vulkan_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:2px
  classDef users_ssh_keys__kid_fw13_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_ssh_keys__kid_k3s_prd_0_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef users_ssh_keys__kid_node1_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:2px
  classDef users_ssh_keys__kid_vulkan_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px
  classDef disk__zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef k3s__zfs_localpv_node_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
style ctx_user_kid fill:#d0d7de,stroke:#8c959f,stroke-width:2px
style ctx_host_k3s_prd_0 fill:#d0d7de,stroke:#8c959f,stroke-width:2px
```
