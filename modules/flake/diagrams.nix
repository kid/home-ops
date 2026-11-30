# Renders den-diagram views of the fleet twice: as mermaid Markdown into
# generated/diagrams/ (a flake-file write hook, so `nix run .#write-flake`
# writes them, and checks.diagrams diffs them), and as themed SVGs for the
# docs site (`diagrams.site`, read by modules/flake/docs/). Follows den's
# "Visualising a Fleet with den-diagram" case study: capture the fleet once
# per class, then project each entity's subtree out of that capture.
{
  den,
  lib,
  inputs,
  self,
  ...
}:
let
  diagram = inputs.den-diagram.lib;
  # Not part of den-diagram's public lib: the %%{init}%% line its renderers
  # prepend, needed for the hand-built pipe-flow graph.
  inherit (import "${inputs.den-diagram}/nix/themes.nix" { inherit lib; }) mermaidFrontmatter;

  targetDir = "generated/diagrams";

  # One pipeline run per class: hosts produce `nixos`, clusters
  # `k8s-manifests`, and clusters, RouterOS devices and named stacks `tofu`.
  captures = lib.genAttrs [ "nixos" "k8s-manifests" "tofu" ] (
    class: den.lib.capture.captureFleet { inherit class; }
  );

  # How a view is drawn. GitHub gets den-diagram's default theme with its
  # %%{init}%% line stripped, so GitHub's own theme applies; the site gets
  # a base16 theme. (Not ELK: nixpkgs' mermaid-cli lacks
  # @mermaid-js/layout-elk, and mermaid silently falls back to dagre.)
  githubStyle = {
    render = diagram.renderers { };
    init = "";
  };
  siteStyle = theme: {
    render = diagram.renderers { inherit theme; };
    init = mermaidFrontmatter theme { };
  };

  stripInit =
    source:
    source
    |> lib.splitString "\n"
    |> builtins.filter (l: !(lib.hasPrefix "%%{init:" l))
    |> lib.concatStringsSep "\n";

  project =
    class: kind: name:
    diagram.projectScope {
      fleetCapture = captures.${class};
      inherit kind name;
      direction = "TD";
    };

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

  # A view: `source` takes a style (githubStyle or siteStyle) and returns
  # mermaid source.
  scopeTopologyView = {
    id = "scopes";
    heading = "Scopes";
    description = ''
      The scopes den creates for this flake: flake → fleet → {network,
      routerosDevice, cluster, host, tofuStack}, with a user scope under
      each host that grants one (`modules/den/policies/fleet.nix`).'';
    source = style: style.render.toScopeTopologyMermaid captures.nixos;
  };

  classView = class: kind: name: {
    id = class;
    heading = "`${class}` content";
    description = ''
      The aspects whose `${class}` content reached ${name}, plus the chain of
      includes above each one: follow the arrows back from a node to find
      where a module came from. Dotted `provides` edges point from a parent
      aspect to the sub-aspect taken from it.'';
    source = style: project class kind name |> diagram.graph.classSlice class |> style.render.toMermaid;
  };

  hostPage = name: {
    title = "host: ${name}";
    label = name;
    views = [
      {
        id = "aspects";
        heading = "Aspects";
        description = ''
          Every aspect that reaches ${name}, by scope. Dashed `-x` edges are
          exclusions and `replaced` edges substitutions. Hexagons are
          parametric aspects, trapezoids sub-aspects reached through
          `provides`, and loose nodes the policies that fired in each scope.'';
        source = style: project "nixos" "host" name |> diagram.graph.aspectsOnly |> style.render.toMermaid;
      }
      (classView "nixos" "host" name)
    ];
  };

  entityPage = class: kind: name: {
    title = "${kind}: ${name}";
    label = name;
    views = [ (classView class kind name) ];
  };

  # Page path (under generated/diagrams/, without .md) → page.
  pageGroups = [
    {
      label = "Fleet";
      pages = {
        "fleet/scope-topology" = {
          title = "Scope topology";
          label = "Scope topology";
          views = [ scopeTopologyView ];
        };
        "fleet/policy-resolution" = {
          title = "Policy resolution";
          label = "Policy resolution";
          views = [
            {
              id = "policies";
              heading = "Policies";
              description = ''
                The scope tree with, on each edge, the policy that created the
                scope it points to.'';
              source = style: style.render.toPolicyResolutionMapMermaid captures.nixos;
            }
          ];
        };
        "fleet/pipe-flow" = {
          title = "Pipe flow";
          label = "Pipe flow";
          views = [
            {
              id = "pipes";
              heading = "Pipes";
              description = ''
                Which scopes feed which through `pipe.collect`
                (`modules/den/policies/pipes.nix`, `firewall-ports.nix`). Each
                circle is a pipe: arrows in come from scopes emitting that quirk,
                arrows out go to scopes collecting it. A scope that does both (e.g.
                k3s-prd-0 and `k3s-nodes`) only receives the other emitters' values;
                it never collects its own. Collect predicates and filters are not
                evaluated, so an arrow means the pipe reaches the scope, not that a
                value survives the filter.'';
              source = style: lib.optionalString (style.init != "") "${style.init}\n" + pipeFlow;
            }
          ];
        };
      };
    }
    {
      label = "Hosts";
      pages = lib.genAttrs' hostNames (name: lib.nameValuePair "hosts/${name}" (hostPage name));
    }
    {
      label = "Clusters";
      pages = lib.genAttrs' (builtins.attrNames den.clusters) (
        name: lib.nameValuePair "clusters/${name}" (entityPage "k8s-manifests" "cluster" name)
      );
    }
    {
      label = "RouterOS";
      pages = lib.genAttrs' (builtins.attrNames den.routerosDevices) (
        name: lib.nameValuePair "routeros/${name}" (entityPage "tofu" "routerosDevice" name)
      );
    }
    {
      label = "Stacks";
      pages = lib.genAttrs' (builtins.attrNames den.tofuStacks) (
        name: lib.nameValuePair "stacks/${name}" (entityPage "tofu" "tofuStack" name)
      );
    }
  ];

  pages = pageGroups |> map (g: g.pages) |> lib.mergeAttrsList;

  # The index page: README.md, so GitHub and MkDocs both open it for the
  # directory.
  indexPath = "README";
  index = {
    title = "Diagrams";
    intro = ''
      Generated by `nix run .#write-flake` (`modules/flake/diagrams.nix`)
      from den's capture of the fleet; do not edit by hand.
    '';
    views = [ scopeTopologyView ];
    outro =
      pageGroups
      |> map (g: ''
        ## ${g.label}

        ${
          g.pages
          |> builtins.attrNames
          |> map (path: "- [${g.pages.${path}.label}](${path}.md)")
          |> lib.concatStringsSep "\n"
        }
      '')
      |> lib.concatStringsSep "\n";
  };

  renderPage =
    viewBlock: page:
    lib.concatStringsSep "\n" (
      [ "# ${page.title}\n" ]
      ++ lib.optional (page ? intro) page.intro
      ++ map (view: ''
        ## ${view.heading}

        ${view.description}

        ${viewBlock view}
      '') page.views
      ++ lib.optional (page ? outro) page.outro
    );

  githubPages =
    pages // { ${indexPath} = index; }
    |> lib.mapAttrs (
      _:
      renderPage (view: ''
        ```mermaid
        ${stripInit (view.source githubStyle)}
        ```'')
    );

  githubDiagramsFor =
    pkgs:
    githubPages
    |> lib.mapAttrsToList (
      path: text: {
        name = "${path}.md";
        path = pkgs.writeText "${baseNameOf path}.md" text;
      }
    )
    |> pkgs.linkFarm "diagrams";

  # mermaid-cli in headless Chromium. Unlike den-diagram's mmdSourceToSvg,
  # a failed render fails the build instead of writing a placeholder.
  mmdToSvg =
    pkgs: theme: name: source:
    let
      fonts = [ pkgs.jetbrains-mono ];
      puppeteerConfig = pkgs.writeText "puppeteer.json" (
        builtins.toJSON {
          args = [
            "--no-sandbox"
            "--disable-dev-shm-usage"
          ];
        }
      );
      mermaidConfig = pkgs.writeText "mermaid.json" (
        builtins.toJSON {
          maxTextSize = 10000000;
          maxEdges = 100000;
          fontFamily = "JetBrains Mono, monospace";
          htmlLabels = false;
        }
      );
    in
    pkgs.runCommand "${name}.svg"
      {
        nativeBuildInputs = [ pkgs.mermaid-cli ];
        FONTCONFIG_FILE = pkgs.makeFontsConf { fontDirectories = fonts; };
      }
      ''
        export HOME=$TMPDIR
        mmdc -q \
          -p ${puppeteerConfig} \
          -c ${mermaidConfig} \
          -b '${theme.background}' \
          -i ${pkgs.writeText "${name}.mmd" source} \
          -o "$TMPDIR/out.svg"
        mv "$TMPDIR/out.svg" "$out"
      '';

  # The docs site's diagram pages, under the same generated/diagrams/
  # paths, so links from the rest of the repo resolve unchanged. Each view
  # is an empty div naming its dark and light SVGs; modules/flake/docs/
  # diagrams.js mounts the one matching the site's colour scheme.
  siteFor =
    {
      pkgs,
      themes,
    }:
    let
      svgFile =
        path: view: variant:
        "${baseNameOf path}-${view.id}.${variant}.svg";

      pageEntries =
        path: page:
        [
          {
            name = "${targetDir}/${path}.md";
            # The table of contents would only take width from the diagrams.
            path = pkgs.writeText "${baseNameOf path}.md" (
              "---\nhide:\n  - toc\n---\n\n"
              + renderPage (
                view:
                ''<div class="diagram" data-dark="${svgFile path view "dark"}" data-light="${svgFile path view "light"}"></div>''
              ) page
            );
          }
        ]
        ++ lib.concatMap (
          view:
          themes
          |> lib.mapAttrsToList (
            variant: theme: {
              name = "${dirOf "${targetDir}/${path}"}/${svgFile path view variant}";
              path = mmdToSvg pkgs theme (baseNameOf path + "-" + view.id + "-" + variant) (
                view.source (siteStyle theme)
              );
            }
          )
        ) page.views;
    in
    {
      tree =
        pages // { ${indexPath} = index; }
        |> lib.mapAttrsToList pageEntries
        |> lib.concatLists
        |> pkgs.linkFarm "diagrams-site";

      nav = [
        { Overview = "${targetDir}/${indexPath}.md"; }
      ]
      ++ map (g: {
        ${g.label} =
          g.pages |> lib.mapAttrsToList (path: page: { ${page.label} = "${targetDir}/${path}.md"; });
      }) pageGroups;
    };
in
{
  options.diagrams.site = lib.mkOption {
    type = lib.types.raw;
    internal = true;
    description = "`{ pkgs, themes }` → the docs site's diagram pages (`tree`) and their `nav`.";
  };

  config = {
    diagrams.site = siteFor;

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
              rsync -rL --checksum --delete --chmod=Du+w,Fu+w "${githubDiagramsFor pkgs}/" "${targetDir}/"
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
              if ! diff -r "${self}/${targetDir}" "${githubDiagramsFor pkgs}"; then
                echo "${targetDir} is stale — run: nix run .#write-flake" >&2
                exit 1
              fi
              touch $out
            '';
      };
  };
}
