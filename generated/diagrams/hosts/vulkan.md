# host: vulkan

## Aspects

Every aspect that reaches vulkan, by scope. Dashed `-x` edges are
exclusions and `replaced` edges substitutions. Hexagons are
parametric aspects, trapezoids sub-aspects reached through
`provides`, and loose nodes the policies that fired in each scope.

```mermaid
graph TD
  vulkan([vulkan]):::root

  subgraph ctx_user_kid["user: kid"]
  user___policy_hm_user_detect_[/"user/<policy:hm-user-detect>"\]:::user___policy_hm_user_detect__c
  shell__atuin_user_kid[/"shell/atuin"\]:::shell__atuin_user_kid_c
  profiles__cli[/"profiles/cli"\]:::profiles__cli_c
  users__define[/"users/define"\]:::users__define_c
  shell__fzf[/"shell/fzf"\]:::shell__fzf_c
  apps__git[/"apps/git"\]:::apps__git_c
  users__hm_defaults_user_kid[/"users/hm-defaults"\]:::users__hm_defaults_user_kid_c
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
  kid --> users__hm_defaults_user_kid
  kid --> den__batteries__host_aspects
  kid --> users__privileged
  profiles__cli --> shell__atuin_user_kid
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
  subgraph ctx_host_vulkan["host: vulkan"]
  acl_users["acl-users"]:::acl_users_c
  ai["ai"]:::ai_c
  dev__arduino[/"dev/arduino"\]:::dev__arduino_c
  shell__atuin_host_vulkan[/"shell/atuin"\]:::shell__atuin_host_vulkan_c
  base["base"]:::base_c
  disk__btrfs[/"disk/btrfs"\]:::disk__btrfs_c
  impermanence__collect[/"impermanence/collect"\]:::impermanence__collect_c
  profiles__desktop[/"profiles/desktop"\]:::profiles__desktop_c
  apps__firefox[/"apps/firefox"\]:::apps__firefox_c
  desktop__gaming[/"desktop/gaming"\]:::desktop__gaming_c
  apps__ghostty[/"apps/ghostty"\]:::apps__ghostty_c
  games__helldivers2[/"games/helldivers2"\]:::games__helldivers2_c
  users__hm_defaults_host_vulkan[/"users/hm-defaults"\]:::users__hm_defaults_host_vulkan_c
  host_collect_app_datasets["host-collect-app-datasets"]:::host_collect_app_datasets_c
  host_collect_k3s_nodes["host-collect-k3s-nodes"]:::host_collect_k3s_nodes_c
  den__batteries__hostname[/"batteries/hostname"\]:::den__batteries__hostname_c
  hostname__os{{"hostname/os"}}:::hostname__os_c
  impermanence["impermanence"]:::impermanence_c
  dev__incus[/"dev/incus"\]:::dev__incus_c
  insecure_predicate["insecure-predicate"]:::insecure_predicate_c
  games__kitten_space_agency[/"games/kitten-space-agency"\]:::games__kitten_space_agency_c
  desktop__kwallet[/"desktop/kwallet"\]:::desktop__kwallet_c
  dev__libvirt[/"dev/libvirt"\]:::dev__libvirt_c
  mutual_provider__transition_default["mutual-provider/transition-default"]:::mutual_provider__transition_default_c
  apps__neovim[/"apps/neovim"\]:::apps__neovim_c
  base__network[/"base/network"\]:::base__network_c
  desktop__noctalia_greeter[/"desktop/noctalia-greeter"\]:::desktop__noctalia_greeter_c
  unfree_predicate__os{{"unfree-predicate/os"}}:::unfree_predicate__os_c
  insecure_predicate__os{{"insecure-predicate/os"}}:::insecure_predicate__os_c
  os_to_host_host_vulkan["os-to-host"]:::os_to_host_host_vulkan_c
  desktop__personal[/"desktop/personal"\]:::desktop__personal_c
  desktop__plasma[/"desktop/plasma"\]:::desktop__plasma_c
  hardware__razer[/"hardware/razer"\]:::hardware__razer_c
  impermanence__rollback_btrfs[/"impermanence/rollback-btrfs"\]:::impermanence__rollback_btrfs_c
  impermanence__rollback_zfs[/"impermanence/rollback-zfs"\]:::impermanence__rollback_zfs_c
  stylix["stylix"]:::stylix_c
  shell__atuin__sync[/"atuin/sync"\]:::shell__atuin__sync_c
  desktop__umbriel[/"desktop/umbriel"\]:::desktop__umbriel_c
  unfree_predicate["unfree-predicate"]:::unfree_predicate_c
  unfree_predicate__user{{"unfree-predicate/user"}}:::unfree_predicate__user_c
  insecure_predicate__user{{"insecure-predicate/user"}}:::insecure_predicate__user_c
  den__batteries__user_aspects_all_[/"batteries/user-aspects(all)"\]:::den__batteries__user_aspects_all__c
  user_aspects_all___transition_default["user-aspects(all)/transition-default"]:::user_aspects_all___transition_default_c
  user_aspects_accept_all_["user-aspects-accept(all)"]:::user_aspects_accept_all__c
  desktop__wayland[/"desktop/wayland"\]:::desktop__wayland_c
  apps__wezterm[/"apps/wezterm"\]:::apps__wezterm_c
  workstation["workstation"]:::workstation_c
  profiles__workstation[/"profiles/workstation"\]:::profiles__workstation_c
  desktop__xdg[/"desktop/xdg"\]:::desktop__xdg_c
  desktop__xremap[/"desktop/xremap"\]:::desktop__xremap_c
  den__batteries__hostname --> hostname__os
  desktop__plasma --> desktop__wayland
  desktop__umbriel --> desktop__kwallet
  impermanence --> impermanence__collect
  impermanence --> impermanence__rollback_btrfs
  impermanence --> impermanence__rollback_zfs
  insecure_predicate --> insecure_predicate__os
  insecure_predicate --> insecure_predicate__user
  profiles__desktop --> ai
  profiles__desktop --> dev__arduino
  profiles__desktop --> apps__firefox
  profiles__desktop --> desktop__gaming
  profiles__desktop --> apps__ghostty
  profiles__desktop --> dev__incus
  profiles__desktop --> games__kitten_space_agency
  profiles__desktop --> apps__neovim
  profiles__desktop --> desktop__noctalia_greeter
  profiles__desktop --> desktop__personal
  profiles__desktop --> desktop__plasma
  profiles__desktop --> stylix
  profiles__desktop --> desktop__umbriel
  profiles__desktop --> apps__wezterm
  profiles__desktop --> profiles__workstation
  profiles__desktop --> desktop__xdg
  profiles__desktop --> desktop__xremap
  profiles__workstation --> base
  profiles__workstation --> users__hm_defaults_host_vulkan
  profiles__workstation --> workstation
  shell__atuin__sync --> shell__atuin_host_vulkan
  unfree_predicate --> unfree_predicate__os
  unfree_predicate --> unfree_predicate__user
  vulkan --> disk__btrfs
  vulkan --> profiles__desktop
  vulkan --> games__helldivers2
  vulkan --> den__batteries__hostname
  vulkan --> impermanence
  vulkan --> dev__libvirt
  vulkan --> base__network
  vulkan --> hardware__razer
  vulkan --> shell__atuin__sync
  end


  classDef root fill:#218bff,stroke:#218bff,color:#1f2328,font-weight:bold
  classDef user___policy_hm_user_detect__c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef acl_users_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef ai_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef apps_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef dev__arduino_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef shell__atuin_user_kid_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef shell__atuin_host_vulkan_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef base_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef disk__btrfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef profiles__cli_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef impermanence__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef users__define_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef profiles__desktop_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef desktop_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef dev_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef disk_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef apps__firefox_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef shell__fzf_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef games_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef desktop__gaming_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef apps__ghostty_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef apps__git_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef hardware_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef games__helldivers2_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef users__hm_defaults_user_kid_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef users__hm_defaults_host_vulkan_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef hm_user_detect_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef den__batteries__host_aspects_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef host_aspects_project_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef host_collect_app_datasets_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef host_collect_k3s_nodes_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef den__batteries__hostname_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef hostname__os_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px
  classDef impermanence_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef dev__incus_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef insecure_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kid_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef games__kitten_space_agency_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef desktop__kwallet_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef dev__libvirt_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef mutual_provider__transition_default_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef apps__neovim_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef base__network_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef desktop__noctalia_greeter_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef unfree_predicate__os_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px
  classDef insecure_predicate__os_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px
  classDef os_to_host_user_kid_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef os_to_host_host_vulkan_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef desktop__personal_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef desktop__plasma_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef users__privileged_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef profiles_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef hardware__razer_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef impermanence__rollback_btrfs_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__rollback_zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef shell_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef users__ssh_keys_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef stylix_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef shell__atuin__sync_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef desktop__umbriel_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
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
  classDef vulkan_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef desktop__wayland_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef apps__wezterm_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef workstation_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef profiles__workstation_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef desktop__xdg_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef desktop__xremap_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef shell__zsh_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
style ctx_user_kid fill:#d0d7de,stroke:#8c959f,stroke-width:2px
style ctx_host_vulkan fill:#d0d7de,stroke:#8c959f,stroke-width:2px
```

## `nixos` content

The aspects whose `nixos` content reached vulkan, plus the chain of
includes above each one: follow the arrows back from a node to find
where a module came from. Dotted `provides` edges point from a parent
aspect to the sub-aspect taken from it.

```mermaid
graph TD
  vulkan([vulkan]):::root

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
  subgraph ctx_host_vulkan["host: vulkan"]
  dev__arduino[/"dev/arduino"\]:::dev__arduino_c
  base["base"]:::base_c
  disk__btrfs[/"disk/btrfs"\]:::disk__btrfs_c
  impermanence__collect[/"impermanence/collect"\]:::impermanence__collect_c
  profiles__desktop[/"profiles/desktop"\]:::profiles__desktop_c
  apps__firefox[/"apps/firefox"\]:::apps__firefox_c
  desktop__gaming[/"desktop/gaming"\]:::desktop__gaming_c
  den__batteries__hostname[/"batteries/hostname"\]:::den__batteries__hostname_c
  hostname__os{{"hostname/os"}}:::hostname__os_c
  impermanence["impermanence"]:::impermanence_c
  dev__incus[/"dev/incus"\]:::dev__incus_c
  insecure_predicate["insecure-predicate"]:::insecure_predicate_c
  desktop__kwallet[/"desktop/kwallet"\]:::desktop__kwallet_c
  dev__libvirt[/"dev/libvirt"\]:::dev__libvirt_c
  base__network[/"base/network"\]:::base__network_c
  desktop__noctalia_greeter[/"desktop/noctalia-greeter"\]:::desktop__noctalia_greeter_c
  unfree_predicate__os{{"unfree-predicate/os"}}:::unfree_predicate__os_c
  insecure_predicate__os{{"insecure-predicate/os"}}:::insecure_predicate__os_c
  desktop__plasma[/"desktop/plasma"\]:::desktop__plasma_c
  hardware__razer[/"hardware/razer"\]:::hardware__razer_c
  impermanence__rollback_btrfs[/"impermanence/rollback-btrfs"\]:::impermanence__rollback_btrfs_c
  impermanence__rollback_zfs[/"impermanence/rollback-zfs"\]:::impermanence__rollback_zfs_c
  stylix["stylix"]:::stylix_c
  desktop__umbriel[/"desktop/umbriel"\]:::desktop__umbriel_c
  unfree_predicate["unfree-predicate"]:::unfree_predicate_c
  desktop__wayland[/"desktop/wayland"\]:::desktop__wayland_c
  workstation["workstation"]:::workstation_c
  profiles__workstation[/"profiles/workstation"\]:::profiles__workstation_c
  den__batteries__hostname --> hostname__os
  desktop__plasma --> desktop__wayland
  desktop__umbriel --> desktop__kwallet
  impermanence --> impermanence__collect
  impermanence --> impermanence__rollback_btrfs
  impermanence --> impermanence__rollback_zfs
  insecure_predicate --> insecure_predicate__os
  profiles__desktop --> dev__arduino
  profiles__desktop --> apps__firefox
  profiles__desktop --> desktop__gaming
  profiles__desktop --> dev__incus
  profiles__desktop --> desktop__noctalia_greeter
  profiles__desktop --> desktop__plasma
  profiles__desktop --> stylix
  profiles__desktop --> desktop__umbriel
  profiles__desktop --> profiles__workstation
  profiles__workstation --> base
  profiles__workstation --> workstation
  unfree_predicate --> unfree_predicate__os
  vulkan --> disk__btrfs
  vulkan --> profiles__desktop
  vulkan --> den__batteries__hostname
  vulkan --> impermanence
  vulkan --> dev__libvirt
  vulkan --> base__network
  vulkan --> hardware__razer
  base -.->|provides| base__network
  end


  classDef root fill:#218bff,stroke:#218bff,color:#1f2328,font-weight:bold
  classDef apps_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef dev__arduino_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef base_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef disk__btrfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef impermanence__collect_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef users__define_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef profiles__desktop_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef desktop_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef dev_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef disk_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef apps__firefox_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef desktop__gaming_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef hardware_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef den__batteries__hostname_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef hostname__os_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:2px
  classDef impermanence_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef dev__incus_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef insecure_predicate_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef kid_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef desktop__kwallet_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef dev__libvirt_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef base__network_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef desktop__noctalia_greeter_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef unfree_predicate__os_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:2px
  classDef insecure_predicate__os_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:2px
  classDef desktop__plasma_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef users__privileged_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef profiles_c fill:#2da44e,stroke:#2da44e,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef hardware__razer_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef impermanence__rollback_btrfs_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef impermanence__rollback_zfs_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef users__ssh_keys_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-dasharray: 3 3,stroke-width:1px
  classDef stylix_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
  classDef desktop__umbriel_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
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
  classDef vulkan_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef desktop__wayland_c fill:#a475f9,stroke:#a475f9,color:#1f2328,stroke-width:3px
  classDef workstation_c fill:#e85aad,stroke:#e85aad,color:#1f2328,stroke-width:3px
  classDef profiles__workstation_c fill:#218bff,stroke:#218bff,color:#1f2328,stroke-width:3px
style ctx_user_kid fill:#d0d7de,stroke:#8c959f,stroke-width:2px
style ctx_host_vulkan fill:#d0d7de,stroke:#8c959f,stroke-width:2px
```
