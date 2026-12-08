# treefmt config.
{ inputs, ... }:
{
  flake-file.inputs.treefmt-nix = {
    url = "github:numtide/treefmt-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  imports = [ inputs.treefmt-nix.flakeModule ];

  perSystem = {
    treefmt = {
      flakeCheck = true;
      settings.excludes = [
        "*.sops.*"
        # nixidy's own YAML output has no document-start marker.
        "generated/manifests/**"
      ];
      programs = {
        nixfmt.enable = true;
        deadnix.enable = true;
        statix.enable = true;
        just.enable = true;
        yamlfmt.enable = true;
        yamlfmt.settings = {
          formatter = {
            indent = 2;
            indentless_arrays = false;
            include_document_start = true;
            eof_newline = true;
            trim_trailing_blank_lines = true;
            retain_line_breaks_single = true;
          };
        };
      };
    };
  };
}
