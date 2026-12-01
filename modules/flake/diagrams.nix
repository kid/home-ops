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

  # How a view is drawn, on which system. GitHub gets den-diagram's default
  # theme with its %%{init}%% line stripped, so GitHub's own theme applies;
  # the site gets a base16 theme. (Not ELK: nixpkgs' mermaid-cli lacks
  # @mermaid-js/layout-elk, and mermaid silently falls back to dagre.)
  githubStyle = system: {
    inherit system;
    theme = diagram.defaultTheme;
    render = diagram.renderers { };
    init = "";
    text = diagram.defaultTheme.rootText;
  };
  # Node text in the background colour: den-diagram's own choice (base07
  # on light schemes) is dark on gruvbox-light's dark accents.
  siteStyle = system: theme: {
    inherit system theme;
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

  # The fleet's networks, all from the inventory: den.fleet.networks (VLANs),
  # den.devices (static addresses), den.clusters (overlays, BGP, the
  # LoadBalancer pool) and each RouterOS device's ports (routerosInputs).
  vlans = den.fleet.networks |> builtins.attrValues |> lib.sort (a: b: a.vlanId < b.vlanId);
  vlanLabel =
    id:
    let
      net = lib.findFirst (n: n.vlanId == id) null vlans;
    in
    if net == null then toString id else "${net.name} (${toString id})";
  portsOf = name: den.aspects.${name}.routerosInputs.base.inputs.ethernet_interfaces or { };
  # Routers: the RouterOS devices with a WAN port.
  routers =
    den.routerosDevices
    |> builtins.attrNames
    |> builtins.filter (
      name:
      portsOf name
      |> builtins.attrValues
      |> builtins.any (port: builtins.elem "WAN" (port.interface_lists or [ ]))
    );
  clusters = builtins.attrValues den.clusters;

  networkFlow =
    style:
    let
      nodeId = s: "n_" + lib.replaceStrings [ "-" " " "." "/" ] [ "_" "_" "_" "_" ] s;
      vlanId = net: nodeId "vlan-${net.name}";
      accent = i: builtins.elemAt style.theme.accentPool (lib.mod i 8);
      solid = colour: "fill:${colour},stroke:${colour},color:${style.text}";
      devicesOn =
        net:
        den.devices
        |> lib.mapAttrsToList (
          name: device:
          device.interfaces
          |> builtins.filter (i: i.network == net.name)
          |> map (i: {
            inherit name;
            inherit (i) address hostNum;
          })
        )
        |> lib.concatLists
        |> lib.sort (a: b: a.hostNum < b.hostNum);
      vlanBlock =
        i: net:
        let
          members = devicesOn net;
          memberId = d: nodeId "${net.name}-${d.name}";
        in
        [ "subgraph ${vlanId net}[\"${net.name} · VLAN ${toString net.vlanId} · ${net.cidr}\"]" ]
        ++ [ "  direction LR" ]
        ++ (
          if members == [ ] then
            [ "  ${nodeId "${net.name}-dhcp"}[\"DHCP clients only\"]" ]
          else
            map (d: "  ${memberId d}[\"${d.name}<br/>${d.address}\"]") members
        )
        ++ [
          "end"
          "style ${vlanId net} stroke:${accent i}"
        ]
        ++ map (d: "style ${memberId d} ${solid (accent i)}") members;
      clusterBlock =
        cluster:
        let
          id = nodeId "cluster-${cluster.name}";
          pool = cluster.networks.loadBalancer or null;
          poolId = nodeId "pool-${cluster.name}";
        in
        [
          "${id}[\"cluster ${cluster.name}<br/>Cilium · AS ${toString cluster.bgp.localAsn}\"]"
          "${vlanId { name = cluster.network; }} --- ${id}"
          "style ${id} ${accentFill style kindAccent.cluster}"
        ]
        ++ map (
          peer: "${nodeId peer.name} <-->|\"BGP · AS ${toString peer.asn} at ${peer.ip}\"| ${id}"
        ) cluster.bgp.peers
        ++ lib.optionals (pool != null) [
          "${poolId}[\"LoadBalancer pool · ${pool.cidr}<br/>${
            pool.assignments |> lib.mapAttrsToList (name: ip: "${name} ${ip}") |> lib.concatStringsSep "<br/>"
          }\"]"
          "${id} -->|advertises| ${poolId}"
          "style ${poolId} ${accentFill style pipeAccent}"
        ]
        ++ lib.optional (
          (cluster.cloudflare.tunnelId or null) != null
        ) "internet -.->|Cloudflare Tunnel| ${id}";
    in
    [
      "graph TD"
      "internet((Internet))"
    ]
    ++ lib.concatMap (router: [
      "${nodeId router}[\"${router} · router\"]"
      "internet ---|WAN| ${nodeId router}"
      # Neutral: the eight VLANs take all eight accents.
      "style ${nodeId router} ${solid style.theme.foreground}"
    ]) routers
    ++ lib.concatLists (lib.imap0 vlanBlock vlans)
    ++ lib.concatMap (
      router: map (net: "${nodeId router} -->|${net.gateway}| ${vlanId net}") vlans
    ) routers
    ++ lib.concatMap clusterBlock clusters
    |> lib.concatStringsSep "\n";

  # The cabling: each RouterOS port's `peer` (modules/fleet/routeros/, one
  # entry per cable), with the VLANs the port carries, and the CAPsMAN
  # Wi-Fi, radiated by the den.devices access points and joined by the
  # den.devices interfaces marked `wifi`, on their network's passphrase
  # group, whichever access point they roam to.
  cablingFlow =
    style:
    let
      nodeId = s: "c_" + lib.replaceStrings [ "-" " " "." "/" ] [ "_" "_" "_" "_" ] s;
      solid = colour: "fill:${colour},stroke:${colour},color:${style.text}";
      # The same accent per VLAN as the topology view.
      netAccent =
        name:
        builtins.elemAt style.theme.accentPool (
          lib.mod (lib.lists.findFirstIndex (net: net.name == name) 0 vlans) 8
        );
      neutral = style.theme.foreground;
      vlanName = id: (lib.findFirst (net: net.vlanId == id) { name = toString id; } vlans).name;
      allVlanIds = map (net: net.vlanId) vlans;

      # What a port carries: its untagged VLAN, its tagged ones, or else
      # its interface lists (the WAN).
      carried =
        port:
        let
          untagged = port.untagged or null;
          tagged = port.tagged or [ ];
          vlanText =
            lib.optional (untagged != null) (vlanName untagged)
            ++ lib.optional (tagged != [ ]) (
              if lib.sort lib.lessThan tagged == lib.sort lib.lessThan allVlanIds then
                "all tagged"
              else
                "${tagged |> map vlanName |> lib.concatStringsSep ", "} tagged"
            );
        in
        if vlanText != [ ] then vlanText else port.interface_lists or [ ];

      cables =
        den.routerosDevices
        |> builtins.attrNames
        |> lib.concatMap (
          router:
          portsOf router
          |> lib.filterAttrs (_: port: port ? peer)
          |> lib.mapAttrsToList (name: port: { inherit router name port; })
        );
      cableEdge = c: {
        line = "${nodeId c.router} ---|\"${
          lib.concatStringsSep " · " (
            [ (c.name + lib.optionalString (c.port.peer ? interface) " ↔ ${c.port.peer.interface}") ]
            ++ carried c.port
          )
        }\"| ${nodeId c.port.peer.node}";
        # A port with one untagged VLAN takes its colour; trunks stay neutral.
        colour =
          if (c.port.untagged or null) != null && (c.port.tagged or [ ]) == [ ] then
            netAccent (vlanName c.port.untagged)
          else
            neutral;
      };

      controllers =
        den.routerosDevices
        |> builtins.attrNames
        |> builtins.filter (name: den.aspects.${name}.routerosInputs ? capsman);
      accessPoints = den.devices |> lib.filterAttrs (_: d: d.accessPoint) |> builtins.attrNames;
      wifiClients =
        den.devices
        |> lib.mapAttrsToList (
          name: device:
          device.interfaces
          |> builtins.filter (i: i.wifi)
          |> map (i: {
            inherit name;
            inherit (i) network;
          })
        )
        |> lib.concatLists;
      wifiEdges =
        map (ap: {
          line = "${nodeId ap} -.- wifi";
          colour = neutral;
        }) accessPoints
        # From the Wi-Fi, so the layout puts the clients after it.
        ++ map (c: {
          line = "wifi -.-|${c.network}| ${nodeId c.name}";
          colour = netAccent c.network;
        }) wifiClients;

      edges = map cableEdge cables ++ wifiEdges;

      nodeNames =
        builtins.attrNames den.routerosDevices
        ++ map (c: c.port.peer.node) cables
        ++ accessPoints
        ++ map (c: c.name) wifiClients
        |> lib.unique;
      nodeDecl =
        name:
        if name == "internet" then
          [ "${nodeId name}((Internet))" ]
        else if den.routerosDevices ? ${name} then
          [
            "${nodeId name}[\"${name}<br/>RouterOS ${
              if builtins.elem name routers then "router" else "switch"
            }\"]"
            "style ${nodeId name} fill:${style.theme.background},stroke:${neutral},stroke-width:2px,color:${neutral}"
          ]
        else if den.devices ? ${name} then
          let
            inherit (den.devices.${name}) interfaces;
          in
          [
            "${nodeId name}[\"${name}<br/>${
              interfaces |> map (i: "${i.network} ${i.address}") |> lib.concatStringsSep "<br/>"
            }\"]"
            "style ${nodeId name} ${solid (netAccent (builtins.head interfaces).network)}"
          ]
        else
          throw "cabling diagram: ${name} is a port's peer but neither a RouterOS device nor in den.devices";
    in
    [ "graph LR" ]
    ++ lib.concatMap nodeDecl nodeNames
    ++ lib.optionals (wifiEdges != [ ]) [
      "wifi((\"Wi-Fi<br/>CAPsMAN on ${lib.concatStringsSep ", " controllers}\"))"
      "style wifi fill:${style.theme.background},stroke:${neutral},color:${neutral}"
    ]
    ++ map (e: e.line) edges
    ++ lib.imap0 (i: e: "linkStyle ${toString i} stroke:${e.colour},stroke-width:2px") edges
    |> lib.concatStringsSep "\n";

  networkTables =
    let
      row = cells: "| ${lib.concatStringsSep " | " cells} |";
      table =
        header: rows:
        lib.concatStringsSep "\n" (
          [
            (row header)
            (row (map (_: "---") header))
          ]
          ++ map row rows
        );
      orDash = v: if v == null || v == "" || v == [ ] then "—" else v;
    in
    ''
      ## VLANs

      ${table
        [
          "Network"
          "VLAN"
          "CIDR"
          "Gateway"
          "Domain"
          "Internet"
          "MTU"
        ]
        (
          map (net: [
            net.name
            (toString net.vlanId)
            net.cidr
            net.gateway
            net.domain
            (
              if net.internetAccess == null then
                "—"
              else if net.internetAccess then
                "yes"
              else
                "no"
            )
            (if net.mtu == null then "default" else toString net.mtu)
          ]) vlans
        )
      }

      ## Cluster networks

      ${table [ "Cluster" "Network" "CIDR" "Purpose" "Pinned addresses" ] (
        lib.concatMap (
          cluster:
          lib.mapAttrsToList (name: net: [
            cluster.name
            name
            net.cidr
            (orDash net.description)
            (orDash (
              net.assignments |> lib.mapAttrsToList (holder: ip: "${holder} ${ip}") |> lib.concatStringsSep ", "
            ))
          ]) cluster.networks
        ) clusters
      )}

      ## Switch ports

      ${
        den.routerosDevices
        |> builtins.attrNames
        |> map (
          name:
          let
            ports = portsOf name;
          in
          ''
            ### ${name}

            ${table [ "Port" "Connected to" "Untagged" "Tagged" "Interface lists" ] (
              ports
              |> builtins.attrNames
              |> lib.naturalSort
              |> map (
                port:
                let
                  p = ports.${port};
                in
                [
                  "`${port}`"
                  (orDash (p.comment or null))
                  (if p ? untagged then vlanLabel p.untagged else "—")
                  (orDash (map vlanLabel (p.tagged or [ ]) |> lib.concatStringsSep ", "))
                  (orDash (lib.concatStringsSep ", " (p.interface_lists or [ ])))
                ]
              )
            )}
          ''
        )
        |> lib.concatStringsSep "\n"
      }
    '';

  # Each cluster's Flux Kustomizations, one per app (written by
  # modules/den/batteries/kubernetes/nixidy-defaults.nix), and their
  # dependsOn. Read from the rendering system's nixidy env: evaluating one
  # builds its CRD schemas (import-from-derivation), and only app names,
  # namespaces and dependsOn are read, the same on every system.
  fluxFlow =
    cluster: style:
    let
      env = self.nixidyEnvs.${style.system}.${cluster.name}.config;
      names = builtins.filter (name: name != env.nixidy.appOfApps.name) env.nixidy.publicApps;
      appOf = name: env.applications.${name};
      nodeId = name: "k_" + lib.replaceStrings [ "-" ] [ "_" ] name;
      namespaces =
        names
        |> map (name: (appOf name).namespace)
        |> lib.unique
        |> lib.sort lib.lessThan;
      # The theme has eight accents and the cluster more namespaces, so
      # each round of eight gets its own app style: solid fills, then
      # outlines, then dashed outlines. A namespace's box takes its colour.
      namespaceStyle =
        namespace:
        let
          index = lib.lists.findFirstIndex (ns: ns == namespace) 0 namespaces;
          round = lib.mod (index / 8) 3;
          colour = builtins.elemAt style.theme.accentPool (lib.mod index 8);
          dashed = lib.optionalString (round == 2) ",stroke-dasharray:5 3";
          outline = "fill:${style.theme.background},stroke:${colour},stroke-width:2px,color:${colour}";
        in
        {
          app =
            builtins.elemAt [
              "fill:${colour},stroke:${colour},color:${style.text}"
              outline
              outline
            ] round
            + dashed;
          box = "fill:${style.theme.clusterBg},stroke:${colour},stroke-width:2px,color:${colour}${dashed}";
        };
      boxId = namespace: "ns_" + lib.replaceStrings [ "-" ] [ "_" ] namespace;
    in
    [ "graph LR" ]
    ++ lib.concatMap (
      namespace:
      [ "subgraph ${boxId namespace}[\"${namespace}\"]" ]
      ++ map (name: "  ${nodeId name}[\"${name}\"]") (
        builtins.filter (name: (appOf name).namespace == namespace) names
      )
      ++ [ "end" ]
    ) namespaces
    ++ lib.concatMap (
      name: map (dep: "${nodeId dep} --> ${nodeId name}") (lib.unique (appOf name).flux.dependsOn)
    ) names
    ++ map (name: "style ${nodeId name} ${(namespaceStyle (appOf name).namespace).app}") names
    ++ map (namespace: "style ${boxId namespace} ${(namespaceStyle namespace).box}") namespaces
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
    "fleet/flux" = {
      title = "Flux apps";
      label = "Flux apps";
      views = map (cluster: {
        id = "flux-${cluster.name}";
        heading = "Cluster ${cluster.name}";
        description = ''
          Every app's Flux Kustomization in ${cluster.name}, in a box per
          namespace. An arrow from A to B means B's `flux.dependsOn` lists A:
          Flux applies B only once A is Ready. Apps without arrows reconcile
          independently.'';
        source = style: lib.optionalString (style.init != "") "${style.init}\n" + fluxFlow cluster style;
      }) clusters;
    };
    "fleet/network" = {
      title = "Network";
      label = "Network";
      views = [
        {
          id = "network";
          heading = "Topology";
          description = ''
            Every VLAN behind the router, with the devices that have a static
            lease on it (`modules/inventory/networks.nix`, `devices.nix`, and
            the hosts' and RouterOS devices' own entries), and each cluster:
            its nodes' VLAN, its BGP session with the router and the
            LoadBalancer pool it advertises (`modules/fleet/clusters/`).'';
          source = style: lib.optionalString (style.init != "") "${style.init}\n" + networkFlow style;
        }
        {
          id = "cabling";
          heading = "Cabling";
          description = ''
            Every cable, from each RouterOS port's `peer`
            (`modules/fleet/routeros/`), labelled with the port, the peer's
            interface when it names one, and the VLANs the port carries; a
            port with one untagged VLAN takes that VLAN's colour. Dotted: the
            CAPsMAN Wi-Fi, radiated by the access points and joined by the
            den.devices interfaces marked `wifi`, on their network's
            passphrase group.'';
          source = style: lib.optionalString (style.init != "") "${style.init}\n" + cablingFlow style;
        }
      ];
      outro = networkTables;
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

  githubPagesFor =
    system:
    pages // { ${indexPath} = index; }
    |> lib.mapAttrs (
      _:
      renderPage (view: ''
        ```mermaid
        ${stripInit (view.source (githubStyle system))}
        ```'')
    );

  githubDiagramsFor =
    pkgs:
    githubPagesFor pkgs.stdenv.hostPlatform.system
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
  # paths, so links from the rest of the repo resolve unchanged, and the
  # hand-written pages given as `markdown` (site path without .md → text),
  # whose ```mermaid fences GitHub renders itself. Each view becomes an
  # empty div naming its dark and light SVGs; modules/flake/docs/
  # diagrams.js mounts the one matching the site's colour scheme.
  siteFor =
    {
      pkgs,
      themes,
      markdown ? { },
    }:
    let
      svgFile =
        sitePath: view: variant:
        "${baseNameOf sitePath}-${view.id}.${variant}.svg";
      divFor =
        sitePath: view:
        ''<div class="diagram" data-dark="${svgFile sitePath view "dark"}" data-light="${svgFile sitePath view "light"}"></div>'';
      svgEntries =
        sitePath:
        lib.concatMap (
          view:
          themes
          |> lib.mapAttrsToList (
            variant: theme: {
              name =
                lib.optionalString (dirOf sitePath != ".") "${dirOf sitePath}/" + svgFile sitePath view variant;
              path = mmdToSvg pkgs theme "${baseNameOf sitePath}-${view.id}-${variant}" (
                view.source (siteStyle pkgs.stdenv.hostPlatform.system theme)
              );
            }
          )
        );

      pageEntries =
        path: page:
        let
          sitePath = "${targetDir}/${path}";
        in
        [
          {
            name = "${sitePath}.md";
            # The table of contents would only take width from the diagrams.
            path = pkgs.writeText "${baseNameOf path}.md" (
              lib.optionalString (page.views != [ ]) "---\nhide:\n  - toc\n---\n\n"
              + renderPage (divFor sitePath) page
            );
          }
        ]
        ++ svgEntries sitePath page.views;

      fencedEntries =
        sitePath: text:
        let
          chunks = lib.splitString "```mermaid\n" text;
          fences = lib.imap1 (
            i: chunk:
            let
              parts = lib.splitString "\n```" chunk;
            in
            {
              view = {
                id = "mermaid-${toString i}";
                source = style: lib.optionalString (style.init != "") "${style.init}\n" + lib.head parts;
              };
              rest = lib.concatStringsSep "\n```" (lib.tail parts);
            }
          ) (lib.tail chunks);
        in
        [
          {
            name = "${sitePath}.md";
            path = pkgs.writeText "${baseNameOf sitePath}.md" (
              lib.head chunks + lib.concatMapStrings (f: divFor sitePath f.view + f.rest) fences
            );
          }
        ]
        ++ svgEntries sitePath (map (f: f.view) fences);
    in
    {
      tree =
        (pages // { ${indexPath} = index; } |> lib.mapAttrsToList pageEntries)
        ++ lib.mapAttrsToList fencedEntries markdown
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
    description = "`{ pkgs, themes, markdown }` → the docs site's diagram pages and hand-written pages with their diagrams as SVGs (`tree`), and the diagram pages' `nav`.";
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
