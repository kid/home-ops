# tofuStack: cloudflare (tofu)

Aspects whose `tofu` content reaches this scope, with the include
edges that brought them in. Hexagons are parametric aspects, trapezoids
are sub-aspects reached through `provides`, and loose nodes are the
policies that fired in each scope.

```mermaid
graph LR
  cloudflare([cloudflare]):::root

  subgraph ctx_tofuStack_cloudflare["tofuStack: cloudflare"]
  cloudflare__dns[/"cloudflare/dns"\]:::cloudflare__dns_c
  tofu_stack_to_tofu["tofu-stack-to-tofu"]:::tofu_stack_to_tofu_c
  cloudflare__tofu_state[/"cloudflare/tofu-state"\]:::cloudflare__tofu_state_c
  tofuStack["tofuStack"]:::tofuStack_c
  cloudflare --> cloudflare__dns
  cloudflare --> cloudflare__tofu_state
  tofuStack --> cloudflare
  end


  classDef root fill:#218bff,stroke:#218bff,color:#1f2328,font-weight:bold
  classDef cloudflare_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-width:3px
  classDef cloudflare__dns_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef tofu_stack_to_tofu_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:2px,stroke-dasharray: 8 4
  classDef cloudflare__tofu_state_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef tofuStack_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-width:3px
style ctx_tofuStack_cloudflare fill:#d0d7de,stroke:#8c959f,stroke-width:2px
```
