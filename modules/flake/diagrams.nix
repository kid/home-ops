# Renders den-diagram's fleet views twice: as mermaid Markdown into
# generated/diagrams/ (a flake-file write hook, so `nix run .#write-flake`
# writes them, and checks.diagrams diffs them), and as themed SVGs for the
# docs site (`diagrams.site`, read by modules/flake/docs/). Follows den's
# "Visualising a Fleet with den-diagram" case study, minus its per-host
# aspect graphs, which are unreadable at this fleet's size.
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

  # One pipeline run over the whole fleet.
  fleetCapture = den.lib.capture.captureFleet { };

  # How a view is drawn. GitHub gets den-diagram's default theme with its
  # %%{init}%% line stripped, so GitHub's own theme applies; the site gets
  # a base16 theme. (Not ELK: nixpkgs' mermaid-cli lacks
  # @mermaid-js/layout-elk, and mermaid silently falls back to dagre.)
  githubStyle = {
    theme = diagram.defaultTheme;
    render = diagram.renderers { };
    init = "";
    text = diagram.defaultTheme.rootText;
  };
  # Node text in the background colour: den-diagram's own choice (base07
  # on light schemes) is dark on gruvbox-light's dark accents.
  siteStyle = theme: {
    inherit theme;
    render = diagram.renderers { inherit theme; };
    init = mermaidFrontmatter theme { };
    text = theme.background;
  };

  # Accent slots (theme.accentPool, base08..base0F) per entity kind:
  # den-diagram's own for hosts, and for the kinds it doesn't know (it
  # would draw them in the plain node colour, grey on grey in a dark theme)
  # the slots it leaves free.
  kindAccent = {
    routerosDevice = 0;
    network = 2;
    host = 3;
    cluster = 6;
    tofuStack = 7;
  };
  pipeAccent = 4;
  accentFill =
    style: slot:
    let
      colour = builtins.elemAt style.theme.accentPool slot;
    in
    "fill:${colour},stroke:${colour},color:${style.text}";

  # Rewrites den-diagram's `style` lines: the style's text colour on every
  # node, and an accent for those left at the plain node colour, by the
  # kind in the node id (`fleet_fleet_network_Guest`).
  colourKinds =
    style: source:
    source
    |> lib.splitString "\n"
    |> map (
      line:
      let
        m = builtins.match "  style ([^ ]+) fill:([^,]+),stroke:([^,]+),color:.*" line;
        id = lib.elemAt m 0;
        kind = builtins.match "(.*_)?(network|cluster|routerosDevice|tofuStack)_.*" id;
      in
      if m == null then
        line
      else if lib.elemAt m 1 == style.theme.nodeBg && kind != null then
        "  style ${id} ${accentFill style kindAccent.${lib.elemAt kind 1}}"
      else
        "  style ${id} fill:${lib.elemAt m 1},stroke:${lib.elemAt m 2},color:${style.text}"
    )
    |> lib.concatStringsSep "\n";

  stripInit =
    source:
    source
    |> lib.splitString "\n"
    |> builtins.filter (l: !(lib.hasPrefix "%%{init:" l))
    |> lib.concatStringsSep "\n";

  # A scope id is `kind=name` pairs, e.g. `fleet=fleet,host=fw13`.
  scopeName =
    kind: scope:
    scope
    |> lib.splitString ","
    |> lib.findFirst (lib.hasPrefix "${kind}=") "${kind}=${scope}"
    |> lib.removePrefix "${kind}=";

  # den-diagram's toPipeFlowMermaid only draws pipes between hosts, and
  # renders nothing here: this fleet's pipes run between networks,
  # clusters, hosts and RouterOS devices. So draw the same capture data
  # for any scope kind: each emitting scope is a box of the aspects that
  # emit (pipeProducers), each pipe one node, and each collecting scope
  # (collect stages) an arrow's target, so a pipe's n emitters and m
  # collectors take n + m edges, not n × m.
  pipeFlow =
    style:
    let
      inherit (fleetCapture) pipeProducers scopedPipeEffects scopeEntityKind;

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

      # Emissions into pipes that something collects.
      emitters =
        pipeProducers
        |> map (p: {
          inherit (p) scope;
          aspect = p.aspectIdentity;
          pipe = p.pipeName;
        })
        |> builtins.filter (e: builtins.elem e.pipe piped)
        |> lib.unique;

      sanitize = lib.replaceStrings [ "=" "," "-" "/" ] [ "_" "__" "_" "_" ];
      scopeId = scope: "s_" + sanitize scope;
      pipeId = pipe: "p_" + sanitize pipe;
      aspectId = e: "a_" + sanitize "${e.scope}__${e.aspect}";
      kindOf = scope: scopeEntityKind.${scope};
      kindFill = scope: accentFill style kindAccent.${kindOf scope};

      emittingScopes = emitters |> map (e: e.scope) |> lib.unique;
      collectingOnly =
        collectors
        |> map (c: c.scope)
        |> lib.unique
        |> builtins.filter (scope: !builtins.elem scope emittingScopes);
      aspectsOf =
        scope:
        emitters
        |> builtins.filter (e: e.scope == scope)
        |> map (e: {
          inherit (e) scope aspect;
        })
        |> lib.unique;

      # An emitting scope is a box of its emitting aspects, a scope that
      # only collects a plain node.
      scopeDecls =
        map (scope: ''
          subgraph ${scopeId scope}["${kindOf scope}: ${scopeName (kindOf scope) scope}"]
          ${aspectsOf scope |> map (e: "  ${aspectId e}[\"${e.aspect}\"]") |> lib.concatStringsSep "\n"}
          end'') emittingScopes
        ++ map (
          scope: "${scopeId scope}[\"${kindOf scope}: ${scopeName (kindOf scope) scope}\"]"
        ) collectingOnly;
    in
    # Top-down: emitters, pipes and collectors each form a row, which runs
    # wide; left-right stacked each into a tall column.
    [ "graph TD" ]
    ++ map (pipe: "${pipeId pipe}((\"${pipe}\"))") piped
    ++ scopeDecls
    ++ map (e: "${aspectId e} --> ${pipeId e.pipe}") emitters
    ++ map (c: "${pipeId c.pipe} --> ${scopeId c.scope}") collectors
    ++ map (pipe: "style ${pipeId pipe} ${accentFill style pipeAccent}") piped
    ++ lib.concatMap (
      scope: map (e: "style ${aspectId e} ${kindFill scope}") (aspectsOf scope)
    ) emittingScopes
    ++ map (scope: "style ${scopeId scope} ${kindFill scope}") collectingOnly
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
    source = style: style.render.toScopeTopologyMermaid fleetCapture |> colourKinds style;
  };

  # Page path (under generated/diagrams/, without .md) → page: its `views`,
  # or `markdown` as is.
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
          source = style: style.render.toPolicyResolutionMapMermaid fleetCapture |> colourKinds style;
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
            Which aspects feed which scopes through `pipe.collect`
            (`modules/den/policies/pipes.nix`, `firewall-ports.nix`). Each
            box is a scope, holding the aspects in it that emit into a pipe;
            each circle is a pipe, and its arrows out go to the scopes that
            collect it. A scope that both emits and collects a pipe (e.g.
            k3s-prd-0 and `k3s-nodes`) only receives the other emitters'
            values. Collect predicates and filters are not evaluated, so an
            arrow means the pipe reaches the scope, not that a value survives
            the filter.'';
          source = style: lib.optionalString (style.init != "") "${style.init}\n" + pipeFlow style;
        }
      ];
    };
    # den-diagram's summary also counts and tabulates a scope kind this
    # fleet doesn't use: drop both.
    "fleet/summary" = {
      label = "Summary";
      views = [ ];
      markdown =
        diagram.text.fleetSummary fleetCapture
        |> lib.splitString "\n## "
        |> builtins.filter (section: !lib.hasPrefix "Environments\n" section)
        |> lib.concatStringsSep "\n## "
        |> lib.splitString "\n"
        |> map (
          line:
          let
            rest = builtins.match "- \\*\\*[0-9]+\\*\\* environments, (.*)" line;
          in
          if rest == null then line else "- ${lib.head rest}"
        )
        |> lib.concatStringsSep "\n";
    };
  };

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
    outro = ''
      ## Views

      ${
        pages
        |> lib.mapAttrsToList (path: page: "- [${page.label}](${path}.md)")
        |> lib.concatStringsSep "\n"
      }
    '';
  };

  renderPage =
    viewBlock: page:
    page.markdown or (lib.concatStringsSep "\n" (
      [ "# ${page.title}\n" ]
      ++ lib.optional (page ? intro) page.intro
      ++ map (view: ''
        ## ${view.heading}

        ${view.description}

        ${viewBlock view}
      '') page.views
      ++ lib.optional (page ? outro) page.outro
    ));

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
              lib.optionalString (page.views != [ ]) "---\nhide:\n  - toc\n---\n\n"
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
      ++ lib.mapAttrsToList (path: page: { ${page.label} = "${targetDir}/${path}.md"; }) pages;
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
