# Renders den-diagram's fleet views as mermaid into generated/diagrams/ and as themed SVGs for the docs site.
{
  den,
  lib,
  inputs,
  cidrLib,
  self,
  ...
}:
let
  diagram = inputs.den-diagram.lib;
  # Not public in den-diagram: the %%{init}%% line its renderers prepend.
  inherit (import "${inputs.den-diagram}/nix/themes.nix" { inherit lib; }) mermaidFrontmatter;

  targetDir = "generated/diagrams";

  fleetCapture = den.lib.capture.captureFleet { };

  # Not ELK: nixpkgs' mermaid-cli lacks @mermaid-js/layout-elk.
  githubStyle = system: {
    inherit system;
    theme = diagram.defaultTheme;
    render = diagram.renderers { };
    init = "";
    text = diagram.defaultTheme.rootText;
  };
  # den-diagram's text colour is unreadable on gruvbox-light's accents.
  siteStyle = system: theme: {
    inherit system theme;
    render = diagram.renderers { inherit theme; };
    init = mermaidFrontmatter theme { };
    text = theme.background;
  };

  # den-diagram draws kinds it doesn't know grey on grey in dark themes.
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

  # den-diagram's scope topology and policy resolution renderers hardcode TD.
  leftToRight = lib.replaceStrings [ "\ngraph TD\n" ] [ "\ngraph LR\n" ];

  scopeName =
    kind: scope:
    scope
    |> lib.splitString ","
    |> lib.findFirst (lib.hasPrefix "${kind}=") "${kind}=${scope}"
    |> lib.removePrefix "${kind}=";
  scopeLabel =
    scope:
    let
      kind = fleetCapture.scopeEntityKind.${scope};
    in
    "${kind}: ${scopeName kind scope}";
  sanitize = lib.replaceStrings [ "=" "," "-" "/" ] [ "_" "__" "_" "_" ];
  scopeId = scope: "s_" + sanitize scope;

  # den-diagram's toPipeFlowMermaid only draws pipes between hosts.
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

      emitters =
        pipeProducers
        |> map (p: {
          inherit (p) scope;
          aspect = p.aspectIdentity;
          pipe = p.pipeName;
        })
        |> builtins.filter (e: builtins.elem e.pipe piped)
        |> lib.unique;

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

      scopeDecls =
        map (scope: ''
          subgraph ${scopeId scope}["${scopeLabel scope}"]
          ${aspectsOf scope |> map (e: "  ${aspectId e}[\"${e.aspect}\"]") |> lib.concatStringsSep "\n"}
          end'') emittingScopes
        ++ map (scope: "${scopeId scope}[\"${scopeLabel scope}\"]") collectingOnly;
    in
    [ "graph LR" ]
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

  # den-diagram's toPipeFlowMermaid only draws pipes between hosts of an environment.
  pipeFeeds =
    style:
    let
      inherit (fleetCapture)
        scopeContexts
        scopeParent
        scopeEntityKind
        scopedClassImports
        scopedPipeEffects
        ;
      scopes = builtins.attrNames scopeContexts;

      # den's findMatchingSiblings/findMatchingAll (assemble-pipes.nix), which den doesn't export.
      matches =
        stage: collector: source:
        let
          ctx = scopeContexts.${source};
          args = builtins.functionArgs stage.fn;
          required = args |> lib.filterAttrs (_: optional: !optional) |> builtins.attrNames;
          ownKinds =
            if scopeEntityKind.${source} or null != null then
              [ scopeEntityKind.${source} ]
            else
              builtins.filter (k: ctx ? ${k}) den.lib.schemaUtil.schemaEntityKinds;
        in
        source != collector
        && (
          stage.__pipeStage == "collectAll"
          || scopeParent.${source} or null == scopeParent.${collector} or null
        )
        && builtins.all (k: ctx ? ${k}) required
        && builtins.all (k: builtins.elem k required) ownKinds
        && stage.fn ctx;

      emits = pipe: scope: (scopedClassImports.${scope} or { }).${pipe} or [ ] != [ ];

      feeds =
        scopedPipeEffects
        |> lib.mapAttrsToList (
          collector: effects:
          lib.concatMap (
            e:
            (e.stages or [ ])
            |> builtins.filter (
              s:
              builtins.elem (s.__pipeStage or null) [
                "collect"
                "collectAll"
              ]
            )
            |> lib.concatMap (
              stage:
              scopes
              |> builtins.filter (source: emits e.pipeName source && matches stage collector source)
              |> map (from: {
                inherit from;
                to = collector;
                pipe = e.pipeName;
              })
            )
          ) effects
        )
        |> lib.concatLists
        |> lib.unique;

      pipes = feeds |> map (f: f.pipe) |> lib.unique;
      # Edges grouped by pipe, so linkStyle indices follow pipe order.
      edges = lib.concatMap (pipe: builtins.filter (f: f.pipe == pipe) feeds) pipes;
      pipeColour =
        pipe:
        builtins.elemAt style.theme.accentPool (
          lib.mod (3 * lib.lists.findFirstIndex (p: p == pipe) 0 pipes) (
            builtins.length style.theme.accentPool
          )
        );

      nodes =
        edges
        |> lib.concatMap (f: [
          f.from
          f.to
        ])
        |> lib.unique;
    in
    [ "graph LR" ]
    ++ map (scope: "${scopeId scope}[\"${scopeLabel scope}\"]") nodes
    ++ map (f: "${scopeId f.from} -->|${f.pipe}| ${scopeId f.to}") edges
    ++ lib.imap0 (i: f: "linkStyle ${toString i} stroke:${pipeColour f.pipe},stroke-width:2px") edges
    ++ map (
      scope: "style ${scopeId scope} ${accentFill style kindAccent.${scopeEntityKind.${scope}}}"
    ) nodes
    |> lib.concatStringsSep "\n";

  vlans = den.fleet.networks |> builtins.attrValues |> lib.sort (a: b: a.vlanId < b.vlanId);
  vlanLabel =
    id:
    let
      net = lib.findFirst (n: n.vlanId == id) null vlans;
    in
    if net == null then toString id else "${net.name} (${toString id})";
  portsOf = name: den.aspects.${name}.routerosInputs.base.inputs.ethernet_interfaces or { };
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
        ++ [ "  direction TB" ]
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
          addresses =
            pool.assignments
            |> lib.mapAttrsToList (
              name: ip: {
                inherit name ip;
                id = nodeId "pool-${cluster.name}-${name}";
              }
            )
            |> lib.sort (a: b: cidrLib.ipToInt a.ip < cidrLib.ipToInt b.ip);
        in
        [
          "${id}[\"cluster ${cluster.name}<br/>Cilium · AS ${toString cluster.bgp.localAsn}\"]"
          "${vlanId { name = cluster.network; }} --- ${id}"
          "style ${id} ${accentFill style kindAccent.cluster}"
        ]
        ++ map (
          peer: "${nodeId peer.name} <-->|\"BGP · AS ${toString peer.asn} at ${peer.ip}\"| ${id}"
        ) cluster.bgp.peers
        ++ lib.optionals (pool != null) (
          [
            "subgraph ${poolId}[\"LoadBalancer pool · ${pool.cidr}\"]"
            "  direction TB"
          ]
          ++ map (a: "  ${a.id}[\"${a.name}<br/>${a.ip}\"]") addresses
          ++ [
            "end"
            "${id} -->|advertises| ${poolId}"
            "style ${poolId} stroke:${builtins.elemAt style.theme.accentPool pipeAccent}"
          ]
          ++ map (a: "style ${a.id} ${accentFill style pipeAccent}") addresses
        )
        ++ lib.optional (
          (cluster.cloudflare.tunnelId or null) != null
        ) "internet -.->|Cloudflare Tunnel| ${id}";
    in
    [
      "graph LR"
      "internet((Internet))"
    ]
    ++ lib.concatMap (router: [
      "${nodeId router}[\"${router} · router\"]"
      "internet ---|WAN| ${nodeId router}"
      "style ${nodeId router} ${solid style.theme.foreground}"
    ]) routers
    ++ lib.concatLists (lib.imap0 vlanBlock vlans)
    ++ lib.concatMap (
      router: map (net: "${nodeId router} -->|${net.gateway}| ${vlanId net}") vlans
    ) routers
    ++ lib.concatMap clusterBlock clusters
    |> lib.concatStringsSep "\n";

  cablingFlow =
    style:
    let
      nodeId = s: "c_" + lib.replaceStrings [ "-" " " "." "/" ] [ "_" "_" "_" "_" ] s;
      solid = colour: "fill:${colour},stroke:${colour},color:${style.text}";
      netAccent =
        name:
        builtins.elemAt style.theme.accentPool (
          lib.mod (lib.lists.findFirstIndex (net: net.name == name) 0 vlans) 8
        );
      neutral = style.theme.foreground;
      vlanName = id: (lib.findFirst (net: net.vlanId == id) { name = toString id; } vlans).name;
      allVlanIds = map (net: net.vlanId) vlans;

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
              if builtins.elem name routers then
                "router"
              else if den.devices.${name}.accessPoint or false then
                "access point"
              else
                "switch"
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

  # Evaluating a nixidy env builds its CRD schemas (IFD), so read only the rendering system's.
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
      # More namespaces than accents: each round of eight gets its own style.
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

  scopeTopologyView = {
    id = "scopes";
    heading = "Scopes";
    description = ''
      The scopes den creates for this flake: flake → fleet → {network,
      routerosDevice, cluster, host, tofuStack}, with a user scope under
      each host that grants one (`modules/den/policies/fleet.nix`).'';
    source =
      style: style.render.toScopeTopologyMermaid fleetCapture |> leftToRight |> colourKinds style;
  };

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
          source =
            style: style.render.toPolicyResolutionMapMermaid fleetCapture |> leftToRight |> colourKinds style;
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
        {
          id = "feeds";
          heading = "Who feeds whom";
          description = ''
            The same pipes from scope to scope: an arrow from A to B means a
            `pipe.collect` at B matches A, and A emits into that pipe (the
            emitting aspects are in the view above). A scope's own
            emissions into a pipe it collects draw no arrow. Collect
            predicates are evaluated here; later stages such as
            `pipe.filter` are not, so a value may still be dropped at the
            scope an arrow reaches.'';
          source = style: lib.optionalString (style.init != "") "${style.init}\n" + pipeFeeds style;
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
    # den-diagram's summary includes a scope kind this fleet doesn't use.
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

  # README.md, so GitHub and MkDocs both open it for the directory.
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

  # Unlike den-diagram's mmdSourceToSvg, a failed render fails the build.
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

  # Same paths as generated/diagrams/, so repo links resolve unchanged.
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
