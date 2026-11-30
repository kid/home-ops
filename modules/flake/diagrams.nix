# Renders den-diagram views of the fleet into generated/diagrams/: a
# flake-file write hook, so `nix run .#write-flake` writes them, and
# checks.diagrams diffs them. Follows den's "Visualising a Fleet with
# den-diagram" case study: capture the fleet once per class, then project
# each entity's subtree out of that capture.
{
  den,
  lib,
  inputs,
  self,
  ...
}:
let
  diagram = inputs.den-diagram.lib;
  render = diagram.renderers { };

  targetDir = "generated/diagrams";

  # One pipeline run per class: hosts produce `nixos`, clusters
  # `k8s-manifests`, and clusters, RouterOS devices and named stacks `tofu`.
  captures = lib.genAttrs [ "nixos" "k8s-manifests" "tofu" ] (
    class: den.lib.capture.captureFleet { inherit class; }
  );

  # Drop den-diagram's %%{init}%% theme line so GitHub applies its own.
  stripInit =
    source:
    source
    |> lib.splitString "\n"
    |> builtins.filter (l: !(lib.hasPrefix "%%{init:" l))
    |> lib.concatStringsSep "\n";

  mermaidSection = heading: description: source: ''
    ## ${heading}

    ${description}

    ```mermaid
    ${stripInit source}
    ```
  '';

  page = title: sections: "# ${title}\n\n" + lib.concatStringsSep "\n" sections;

  project =
    class: kind: name:
    diagram.projectScope {
      fleetCapture = captures.${class};
      inherit kind name;
      direction = "TD";
    };

  classSection =
    class: kind: name:
    project class kind name
    |> diagram.graph.classSlice class
    |> render.toMermaid
    |> mermaidSection "`${class}` content" ''
      The aspects whose `${class}` content reached ${name}, plus the chain of
      includes above each one: follow the arrows back from a node to find
      where a module came from. Dotted `provides` edges point from a parent
      aspect to the sub-aspect taken from it.'';

  hostPage =
    name:
    page "host: ${name}" [
      (
        project "nixos" "host" name
        |> diagram.graph.aspectsOnly
        |> render.toMermaid
        |> mermaidSection "Aspects" ''
          Every aspect that reaches ${name}, by scope. Dashed `-x` edges are
          exclusions and `replaced` edges substitutions. Hexagons are
          parametric aspects, trapezoids sub-aspects reached through
          `provides`, and loose nodes the policies that fired in each scope.''
      )
      (classSection "nixos" "host" name)
    ];

  entityPage =
    class: kind: name:
    page "${kind}: ${name}" [ (classSection class kind name) ];

  hostNames =
    den.hosts
    |> builtins.attrValues
    |> lib.concatMap builtins.attrValues
    |> builtins.filter (host: host.intoAttr != [ ])
    |> map (host: host.name);

  # A scope id is `kind=name` pairs, e.g. `fleet=fleet,host=fw13`.
  scopeName =
    kind: scope:
    scope
    |> lib.splitString ","
    |> lib.findFirst (lib.hasPrefix "${kind}=") "${kind}=${scope}"
    |> lib.removePrefix "${kind}=";

  # den-diagram's toPipeFlowMermaid only draws host-to-host pipes inside
  # `environment` scopes. This fleet has none, and its pipes run between
  # networks, clusters, hosts and RouterOS devices, so draw the same
  # capture data (pipeProducers, collect stages) for any scope kind, with
  # one node per pipe so a pipe's n producers and m collectors take n + m
  # edges, not n × m.
  pipeFlow =
    let
      inherit (captures.nixos) pipeProducers scopedPipeEffects scopeEntityKind;

      producers =
        pipeProducers
        |> map (p: {
          inherit (p) scope;
          pipe = p.pipeName;
        })
        |> lib.unique;

      collectors =
        scopedPipeEffects
        |> lib.mapAttrsToList (
          scope: effects:
          effects
          |> builtins.filter (
            e:
            builtins.any (
              s:
              builtins.elem (s.__pipeStage or null) [
                "collect"
                "collectAll"
              ]
            ) (e.stages or [ ])
          )
          |> map (e: {
            inherit scope;
            pipe = e.pipeName;
          })
        )
        |> lib.concatLists
        |> lib.unique;

      piped = collectors |> map (c: c.pipe) |> lib.unique;

      edges =
        (
          producers
          |> builtins.filter (p: builtins.elem p.pipe piped)
          |> map (p: {
            from = p.scope;
            to = p.pipe;
          })
        )
        ++ map (c: {
          from = c.pipe;
          to = c.scope;
        }) collectors;

      scopeId = scope: "s_" + lib.replaceStrings [ "=" "," "-" ] [ "_" "__" "_" ] scope;
      pipeId = pipe: "p_" + lib.replaceStrings [ "-" ] [ "_" ] pipe;
      nodeId = node: if builtins.elem node piped then pipeId node else scopeId node;

      subgraphs =
        edges
        |> lib.concatMap (e: [
          e.from
          e.to
        ])
        |> lib.unique
        |> builtins.filter (node: !builtins.elem node piped)
        |> lib.groupBy (scope: scopeEntityKind.${scope})
        |> lib.mapAttrsToList (
          kind: scopes: ''
            subgraph kind_${kind}["${kind}"]
            ${
              scopes
              |> map (scope: "  ${scopeId scope}[\"${scopeName kind scope}\"]")
              |> lib.concatStringsSep "\n"
            }
            end''
        );
    in
    [ "graph LR" ]
    ++ map (pipe: "${pipeId pipe}((\"${pipe}\"))") piped
    ++ subgraphs
    ++ map (e: "${nodeId e.from} --> ${nodeId e.to}") edges
    |> lib.concatStringsSep "\n";

  entityPages =
    dir: pageFor: names:
    names
    |> map (name: {
      name = "${dir}/${name}.md";
      value = pageFor name;
    })
    |> lib.listToAttrs;

  scopeTopology = render.toScopeTopologyMermaid captures.nixos;

  fleetPages = {
    "fleet/scope-topology.md" = page "Scope topology" [
      (mermaidSection "Scopes" ''
        The scopes den creates for this flake: flake → fleet → {network,
        routerosDevice, cluster, host, tofuStack}, with a user scope under
        each host that grants one (`modules/den/policies/fleet.nix`).'' scopeTopology)
    ];

    "fleet/policy-resolution.md" = page "Policy resolution" [
      (
        render.toPolicyResolutionMapMermaid captures.nixos
        |> mermaidSection "Policies" ''
          The scope tree with, on each edge, the policy that created the
          scope it points to.''
      )
    ];

    "fleet/pipe-flow.md" = page "Pipe flow" [
      (mermaidSection "Pipes" ''
        Which scopes feed which through `pipe.collect`
        (`modules/den/policies/pipes.nix`, `firewall-ports.nix`). Each
        circle is a pipe: arrows in come from scopes emitting that quirk,
        arrows out go to scopes collecting it. A scope that does both (e.g.
        k3s-prd-0 and `k3s-nodes`) only receives the other emitters' values;
        it never collects its own. Collect predicates and filters are not
        evaluated, so an arrow means the pipe reaches the scope, not that a
        value survives the filter.'' pipeFlow)
    ];
  };

  allEntityPages =
    entityPages "hosts" hostPage hostNames
    // entityPages "clusters" (entityPage "k8s-manifests" "cluster") (builtins.attrNames den.clusters)
    // entityPages "routeros" (entityPage "tofu" "routerosDevice") (
      builtins.attrNames den.routerosDevices
    )
    // entityPages "stacks" (entityPage "tofu" "tofuStack") (builtins.attrNames den.tofuStacks);

  pageIndex =
    pages:
    pages
    |> builtins.attrNames
    |> map (path: "- [${lib.removeSuffix ".md" (baseNameOf path)}](${path})")
    |> lib.concatStringsSep "\n";

  pages =
    fleetPages
    // allEntityPages
    // {
      "README.md" = ''
        # Diagrams

        Generated by `nix run .#write-flake` (`modules/flake/diagrams.nix`)
        from den's capture of the fleet; do not edit by hand.

        ```mermaid
        ${stripInit scopeTopology}
        ```

        ## Fleet

        ${pageIndex fleetPages}

        ## Entities

        ${pageIndex allEntityPages}
      '';
    };

  diagramsFor =
    pkgs:
    pages
    |> lib.mapAttrsToList (
      name: text: {
        inherit name;
        path = pkgs.writeText (baseNameOf name) text;
      }
    )
    |> pkgs.linkFarm "diagrams";
in
{
  flake-file.inputs.den-diagram = {
    url = "github:denful/den-diagram";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake-file.write-hooks = [
    {
      index = 120;
      program =
        pkgs:
        pkgs.writeShellApplication {
          name = "write-diagrams";
          runtimeInputs = [ pkgs.rsync ];
          text = ''
            echo "==> Writing diagrams to ${targetDir}..."
            mkdir -p "${targetDir}"
            rsync -rL --checksum --delete --chmod=Du+w,Fu+w "${diagramsFor pkgs}/" "${targetDir}/"
          '';
        };
    }
  ];

  perSystem =
    { pkgs, ... }:
    {
      checks.diagrams =
        pkgs.runCommandLocal "diagrams-check" { nativeBuildInputs = [ pkgs.diffutils ]; }
          ''
            if ! diff -r "${self}/${targetDir}" "${diagramsFor pkgs}"; then
              echo "${targetDir} is stale — run: nix run .#write-flake" >&2
              exit 1
            fi
            touch $out
          '';
    };
}
