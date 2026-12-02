# OpenTofu on a tofu stack (modules/den/batteries/tofu), named after its
# directory under generated/stacks/ with dashes, e.g. `just tofu clusters-prd plan`.
[positional-arguments]
tofu stack *args:
    shift; secretspec run nix run ".#tofu-{{ stack }}" -- "$@"

hostname := `hostname -s`
nh := if os() == "macos" { "nh darwin" } else { "nh os" }
# kid/home-ops-private, swapped in for the stub at ./private when checked out.
private_dir := env("HOME_OPS_PRIVATE", home_directory() / "Code/kid/home-ops-private")
private := if path_exists(private_dir) == "true" { "--override-input private git+file://" + private_dir } else { "" }

build host=hostname *args:
    {{ nh }} build . --hostname {{ host }} {{ private }} {{ args }}

test host=hostname *args:
    {{ nh }} test . --hostname {{ host }} {{ private }} --ask {{ args }}

switch host=hostname *args:
    {{ nh }} switch . --hostname {{ host }} {{ private }} --ask {{ args }}

boot host=hostname *args:
    {{ nh }} boot . --hostname {{ host }} {{ private }} --ask {{ args }}
