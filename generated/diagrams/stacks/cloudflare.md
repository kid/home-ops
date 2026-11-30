# tofuStack: cloudflare

## `tofu` content

The aspects whose `tofu` content reached cloudflare, plus the chain of
includes above each one: follow the arrows back from a node to find
where a module came from. Dotted `provides` edges point from a parent
aspect to the sub-aspect taken from it.

```mermaid
graph TD
  cloudflare([cloudflare]):::root

  subgraph ctx_tofuStack_cloudflare["tofuStack: cloudflare"]
  cloudflare__dns[/"cloudflare/dns"\]:::cloudflare__dns_c
  cloudflare__tofu_state[/"cloudflare/tofu-state"\]:::cloudflare__tofu_state_c
  tofuStack["tofuStack"]:::tofuStack_c
  cloudflare --> cloudflare__dns
  cloudflare --> cloudflare__tofu_state
  tofuStack --> cloudflare
  end


  classDef root fill:#218bff,stroke:#218bff,color:#1f2328,font-weight:bold
  classDef cloudflare_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-width:3px
  classDef cloudflare__dns_c fill:#fa4549,stroke:#fa4549,color:#1f2328,stroke-width:3px
  classDef cloudflare__tofu_state_c fill:#e16f24,stroke:#e16f24,color:#1f2328,stroke-width:3px
  classDef tofuStack_c fill:#bf8700,stroke:#bf8700,color:#1f2328,stroke-width:3px
style ctx_tofuStack_cloudflare fill:#d0d7de,stroke:#8c959f,stroke-width:2px
```
