# Private work setup, swapped in by `just` with --override-input; ./private is an empty stub.
# Its modules must not declare flake-file.inputs: they'd land in the public flake.nix.
{ inputs, lib, ... }:
{
  flake-file.inputs.private = {
    url = "path:./private";
    flake = false;
  };

  imports = lib.optional (inputs ? private) (inputs.import-tree "${inputs.private}/modules");
}
