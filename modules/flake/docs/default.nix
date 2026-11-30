# The docs site: MkDocs Material over the root README, AGENTS.md,
# charts/README.md and the den-diagram views (modules/flake/diagrams.nix),
# in gruvbox, with each diagram a pre-rendered SVG under svg-pan-zoom.
# Built as `.#docs` (and checks.docs); .github/workflows/docs.yaml
# publishes it to GitHub Pages from main.
{
  config,
  lib,
  inputs,
  self,
  ...
}:
let
  diagram = inputs.den-diagram.lib;

  # The base16 schemes stylix uses (modules/aspects/home/stylix), for the
  # site and its diagrams alike.
  schemes = {
    dark = "gruvbox-dark-medium";
    light = "gruvbox-light-medium";
  };

  # Material's dark (`slate`) and light (`default`) schemes, recoloured.
  schemeCss = selector: p: ''
    [data-md-color-scheme="${selector}"] {
      --md-default-bg-color: ${p.base00};
      --md-default-bg-color--light: ${p.base01};
      --md-default-bg-color--lighter: ${p.base02};
      --md-default-bg-color--lightest: ${p.base03};
      --md-default-fg-color: ${p.base05};
      --md-default-fg-color--light: ${p.base04};
      --md-default-fg-color--lighter: ${p.base03};
      --md-default-fg-color--lightest: ${p.base02};
      --md-primary-fg-color: ${p.base01};
      --md-primary-fg-color--light: ${p.base02};
      --md-primary-fg-color--dark: ${p.base00};
      --md-primary-bg-color: ${p.base05};
      --md-primary-bg-color--light: ${p.base04};
      --md-accent-fg-color: ${p.base0A};
      --md-accent-fg-color--transparent: ${p.base0A}1a;
      --md-accent-bg-color: ${p.base00};
      --md-typeset-a-color: ${p.base0D};
      --md-typeset-table-color: ${p.base02};
      --md-typeset-table-color--light: ${p.base01};
      --md-code-bg-color: ${p.base01};
      --md-code-fg-color: ${p.base05};
      --md-code-hl-color: ${p.base0A};
      --md-code-hl-color--light: ${p.base0A}1a;
      --md-code-hl-keyword-color: ${p.base08};
      --md-code-hl-string-color: ${p.base0B};
      --md-code-hl-number-color: ${p.base09};
      --md-code-hl-constant-color: ${p.base09};
      --md-code-hl-special-color: ${p.base0F};
      --md-code-hl-function-color: ${p.base0D};
      --md-code-hl-name-color: ${p.base05};
      --md-code-hl-operator-color: ${p.base0C};
      --md-code-hl-punctuation-color: ${p.base04};
      --md-code-hl-comment-color: ${p.base03};
      --md-code-hl-generic-color: ${p.base05};
      --md-code-hl-variable-color: ${p.base0E};
      --md-footer-bg-color: ${p.base01};
      --md-footer-bg-color--dark: ${p.base00};
      --md-footer-fg-color: ${p.base05};
      --md-footer-fg-color--light: ${p.base04};
      --md-footer-fg-color--lighter: ${p.base03};
      --md-mermaid-node-bg-color: ${p.base01};
      --md-mermaid-node-fg-color: ${p.base05};
      --md-mermaid-edge-color: ${p.base04};
      --md-mermaid-label-bg-color: ${p.base00};
      --md-mermaid-label-fg-color: ${p.base05};
    }
    [data-md-color-scheme="${selector}"] .md-typeset h1 {
      color: ${p.base0A};
    }
    [data-md-color-scheme="${selector}"] .md-typeset :is(h2, h3) {
      color: ${p.base09};
    }
  '';
in
{
  perSystem =
    { pkgs, system, ... }:
    # The palettes are read from base16-schemes at eval time.
    lib.mkIf (system == "x86_64-linux") (
      let
        palettes = lib.mapAttrs (_: scheme: diagram.paletteFromBase16 { inherit pkgs scheme; }) schemes;

        diagrams = config.diagrams.site {
          inherit pkgs;
          themes = lib.mapAttrs (_: diagram.themeFromPalette) palettes;
        };

        css = pkgs.writeText "site.css" ''
          ${schemeCss "slate" palettes.dark}
          ${schemeCss "default" palettes.light}
          .md-typeset .diagram {
            margin: 1em 0;
            border: 0.05rem solid var(--md-default-fg-color--lightest);
            border-radius: 0.2rem;
            overflow: hidden;
          }
          .md-typeset .diagram object {
            display: block;
            width: 100%;
            min-height: 20rem;
            max-height: 70vh;
          }
          .md-typeset .diagram .diagram-open {
            display: block;
            padding: 0.2rem 0.6rem;
            border-top: 0.05rem solid var(--md-default-fg-color--lightest);
            font-size: 0.7rem;
            text-align: right;
          }
          .md-grid {
            max-width: 80rem;
          }
        '';

        svgPanZoom = pkgs.fetchurl {
          url = "https://cdn.jsdelivr.net/npm/svg-pan-zoom@3.6.2/dist/svg-pan-zoom.min.js";
          hash = "sha256-nI/EGzNZ5pmZB2bdepQ1ldI0qAyICpDfwUuSCic7mdg=";
        };

        nav = [
          { Home = "README.md"; }
          { Conventions = "AGENTS.md"; }
          { Charts = "charts/README.md"; }
          { Diagrams = diagrams.nav; }
        ];

        # JSON values inline, as YAML; the mermaid fence needs a Python tag
        # JSON can't spell.
        mkdocsYml = pkgs.writeText "mkdocs.yml" ''
          site_name: home-ops
          site_url: https://kid.github.io/home-ops/
          repo_url: https://github.com/kid/home-ops
          edit_uri: ""
          docs_dir: docs
          use_directory_urls: false
          theme:
            name: material
            font:
              code: JetBrains Mono
            palette:
              - media: "(prefers-color-scheme: dark)"
                scheme: slate
                primary: custom
                accent: custom
                toggle:
                  icon: material/weather-sunny
                  name: Switch to light mode
              - media: "(prefers-color-scheme: light)"
                scheme: default
                primary: custom
                accent: custom
                toggle:
                  icon: material/weather-night
                  name: Switch to dark mode
            features:
              - navigation.sections
              - navigation.top
              - search.highlight
              - content.code.copy
          extra_css:
            - assets/site.css
          extra_javascript:
            - assets/svg-pan-zoom.min.js
            - assets/diagrams.js
          markdown_extensions:
            - admonition
            - tables
            - pymdownx.highlight
            - pymdownx.superfences:
                custom_fences:
                  - name: mermaid
                    class: mermaid
                    format: !!python/name:pymdownx.superfences.fence_code_format
          nav: ${builtins.toJSON nav}
        '';

        docs =
          pkgs.runCommand "home-ops-docs"
            { nativeBuildInputs = [ (pkgs.python3.withPackages (ps: [ ps.mkdocs-material ])) ]; }
            ''
              mkdir -p docs/charts docs/assets
              cp ${self}/README.md ${self}/AGENTS.md docs/
              cp ${self}/charts/README.md docs/charts/
              cp -rL ${diagrams.tree}/. docs/
              cp ${svgPanZoom} docs/assets/svg-pan-zoom.min.js
              cp ${./diagrams.js} docs/assets/diagrams.js
              cp ${css} docs/assets/site.css
              cp ${mkdocsYml} mkdocs.yml
              mkdocs build --strict --site-dir "$out"
            '';
      in
      {
        packages.docs = docs;
        # A fresh copy: the store's fixed mtimes would let the browser keep
        # a previous build's CSS and JS.
        packages.docs-serve = pkgs.writeShellApplication {
          name = "docs-serve";
          runtimeInputs = [ pkgs.python3 ];
          text = ''
            site=$(mktemp -d)
            trap 'rm -rf "$site"' EXIT
            cp -r --no-preserve=mode ${docs}/. "$site"
            port=''${1:-8000}
            echo "Serving the docs on http://localhost:$port"
            python3 -m http.server --bind 127.0.0.1 --directory "$site" "$port"
          '';
        };
        checks.docs = docs;
      }
    );
}
