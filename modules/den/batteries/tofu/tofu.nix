# "tofu" class: OpenTofu resources an aspect needs outside NixOS and the
# cluster's manifests (Cloudflare tokens, 1Password items, GitHub webhooks,
# RouterOS configuration). Each den entity that owns a stack collects its
# aspects' content into one root module, typed by tofunix's options generated
# from each provider's schema. Tofu orders resources by their references, so
# aspects only name each other's resources, never stacks.
#
# One stack per entity, each collecting its own subtree's `tofu` content,
# under generated/stacks:
#   - a cluster: clusters/<cluster>;
#   - a RouterOS device: routeros/<device>;
#   - a named stack (den.tofuStacks.<name>, e.g. cloudflare), for resources
#     no cluster or device owns: <name>.
# Each root module is written to <dir>/main.tf.json by `nix run .#write-flake`
# (a flake-file write hook; checks.tofu diffs it) and run with
# `just tofu <key> <args>`, its key being its path under generated/stacks,
# dashed (`just tofu routeros-rb5009 plan`). State is in R2, at
# home-ops/<path under generated/stacks>/tofu.tfstate. The evaluated stacks
# are at tofuStacks.<key>.<system>: tofunix builds each provider's schema
# while evaluating, by running tofu on it, so each system gets its own build.
# The root module it renders is the same on every system.
{
  lib,
  config,
  den,
  inputs,
  self,
  withSystem,
  ...
}:
let
  pins = import ./_providers.nix;

  # The R2 bucket the stacks keep their state in (managed by the cloudflare
  # stack, modules/aspects/cloudflare/tofu-state.nix). The endpoint and the
  # credentials come from the environment, set by `just tofu` through
  # secretspec.toml.
  backend = path: {
    terraform.backend.s3 = {
      bucket = "terragrunt";
      key = "home-ops/${path}/tofu.tfstate";
      region = "auto";
      encrypt = true;
      use_path_style = true;
      use_lockfile = true;
      skip_credentials_validation = true;
      skip_metadata_api_check = true;
      skip_region_validation = true;
      skip_requesting_account_id = true;
      skip_s3_checksum = true;
    };
  };

  # Blocks tofunix has no options for, passed through to main.tf.json as
  # written: `module` (e.g. a catalog module a stack still calls),
  # `moved`/`import` (state moves and adoptions), and `untyped.provider`/
  # `untyped.resource` for an untyped provider's configuration and resources
  # (see _providers.nix), added alongside the typed ones.
  extraBlocks =
    { config, pkgs, ... }:
    let
      attrs = lib.types.attrsOf lib.types.anything;
    in
    {
      options = {
        module = lib.mkOption {
          type = lib.types.attrsOf attrs;
          default = { };
        };
        moved = lib.mkOption {
          type = lib.types.listOf (lib.types.attrsOf lib.types.str);
          default = [ ];
        };
        import = lib.mkOption {
          type = lib.types.listOf attrs;
          default = [ ];
        };
        untyped = {
          provider = lib.mkOption {
            type = lib.types.attrsOf (lib.types.attrsOf attrs);
            default = { };
            description = "Provider local name -> alias (`default` for none) -> its configuration, as tofunix's typed `provider`";
          };
          resource = lib.mkOption {
            type = lib.types.attrsOf (lib.types.attrsOf attrs);
            default = { };
            description = "Resource type -> name -> arguments, `provider` included";
          };
        };
        # den's collision validators report through `warnings`.
        warnings = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
        };
      };
      config = {
        final = lib.filterAttrs (_: v: v != { } && v != [ ]) {
          inherit (config) module moved import;
        };
        # tofunix renders `final` from the typed options alone, its
        # `resource` and `provider` as lists of blocks per type/name.
        finalJson = lib.mkForce (
          builtins.toJSON (
            config.final
            // lib.optionalAttrs (config.untyped.resource != { }) {
              resource = lib.zipAttrsWith (_: lib.concatLists) [
                (config.final.resource or { })
                (lib.mapAttrs (_: lib.mapAttrsToList (name: body: { ${name} = body; })) config.untyped.resource)
              ];
            }
            // lib.optionalAttrs (config.untyped.provider != { }) {
              provider =
                (config.final.provider or { })
                // lib.mapAttrs (
                  _:
                  lib.mapAttrsToList (alias: body: body // lib.optionalAttrs (alias != "default") { inherit alias; })
                ) config.untyped.provider;
            }
          )
        );
        # Pretty-printed and key-sorted: what write-flake commits and what
        # tofu runs on, so a diagnostic quotes its own line rather than the
        # whole file.
        finalPackage = lib.mkForce (
          pkgs.runCommandLocal "main.tf.json" { nativeBuildInputs = [ pkgs.jq ]; } ''
            jq --sort-keys . ${pkgs.writeText "main.tf.raw.json" config.finalJson} > $out
          ''
        );
      };
    };

  # tofunix and the pinned providers, built for pkgs' platform. `plugins`
  # are typed (tofunix generates options from their schemas); `cliPlugins`
  # adds the untyped ones a stack only reaches through a module it calls.
  tofunixFor =
    pkgs:
    let
      tfx = import "${inputs.tofunix}/lib" { inherit pkgs; };

      provider =
        pin:
        if pin ? sha256 then
          tfx.mkTerraformProvider {
            inherit (pin)
              owner
              repo
              version
              registry
              ;
            src = pkgs.fetchurl {
              url = "https://github.com/${pin.owner}/terraform-provider-${pin.repo}/releases/download/v${pin.version}/terraform-provider-${pin.repo}_${pin.version}_${pkgs.go.GOOS}_${pkgs.go.GOARCH}.zip";
              sha256 = pin.sha256."${pkgs.go.GOOS}_${pkgs.go.GOARCH}";
            };
          }
        else
          let
            fetched = tfx.mkOpentofuProvider {
              inherit (pin)
                owner
                repo
                version
                hash
                ;
            };
          in
          if pin.patchElf or false && pkgs.stdenv.hostPlatform.isLinux then
            fetched.overrideAttrs (old: {
              nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.autoPatchelfHook ];
            })
          else
            fetched;

      typed = lib.filterAttrs (_: pin: !(pin.untyped or false)) pins;
    in
    {
      inherit tfx;
      plugins = typed |> lib.mapAttrsToList (_: provider);
      cliPlugins = pins |> lib.mapAttrsToList (_: provider);
      # tofu with the given providers, for tofunix's mkCli. Unlike nixpkgs'
      # opentofu.withPlugins, keeps each provider under its own registry:
      # that one files registry.terraform.io providers under
      # registry.opentofu.org, where a module requiring
      # registry.terraform.io/ebogdum/routeros doesn't look.
      tf-pkg.withPlugins =
        plugins:
        pkgs.writeShellApplication {
          name = "tofu";
          text = ''
            NIX_TERRAFORM_PLUGIN_DIR=${
              pkgs.symlinkJoin {
                name = "tofu-providers";
                paths = plugins null |> map (p: "${p}/libexec/terraform-providers");
              }
            } exec ${lib.getExe pkgs.opentofu} "$@"
          '';
        };
    };

  # Evaluates an entity's collected content into its stack, rooted at
  # generated/stacks/<path>, at flake.tofuStacks.<path, dashed>.<system>.
  instantiateStack =
    { name, path }:
    let
      dir = "generated/stacks/${path}";
    in
    den.lib.policy.instantiate {
      inherit name;
      class = "tofu";
      intoAttr = [
        "tofuStacks"
        (lib.replaceStrings [ "/" ] [ "-" ] path)
      ];
      instantiate =
        { modules, ... }:
        lib.genAttrs config.systems (
          system:
          withSystem system (
            { pkgs, ... }:
            let
              inherit (tofunixFor pkgs) tfx plugins;
            in
            tfx.mkModule {
              sources = plugins;
              moduleConfig.imports = modules ++ [
                (backend path)
                extraBlocks
              ];
            }
            // {
              inherit dir;
            }
          )
        );
    };

  # Every stack, keyed by its app name: tofu-<key>.
  stacks = config.flake.tofuStacks or { } |> lib.mapAttrs' (key: lib.nameValuePair "tofu-${key}");

  stackJson = module: lib.foldr lib.warn module.config.finalPackage module.config.warnings;
in
{
  flake-file.inputs.tofunix = {
    # v3.0.2
    url = "gitlab:TECHNOFAB/tofunix/95c8201f1605c0fadc51fbd03ff117d84ce30735";
    flake = false;
  };

  den.classes.tofu = {
    description = "OpenTofu resources collected into one root module per cluster, RouterOS device or named stack";
  };

  den.policies.cluster-to-tofu =
    { cluster, ... }:
    lib.optionals cluster.tofu.enable [
      (instantiateStack {
        name = "${cluster.name}-tofu";
        path = "clusters/${cluster.name}";
      })
    ];

  den.policies.routeros-device-to-tofu =
    { routerosDevice, ... }:
    [
      (instantiateStack {
        name = "${routerosDevice.name}-tofu";
        path = "routeros/${routerosDevice.name}";
      })
    ];

  den.policies.tofu-stack-to-tofu =
    { tofuStack, ... }:
    [
      (instantiateStack {
        name = "${tofuStack.name}-tofu";
        path = tofuStack.name;
      })
    ];

  den.schema.cluster.includes = [ den.policies.cluster-to-tofu ];
  den.schema.routerosDevice.includes = [ den.policies.routeros-device-to-tofu ];
  den.schema.tofuStack.includes = [ den.policies.tofu-stack-to-tofu ];

  # `nix run .#write-flake` also writes every stack's main.tf.json.
  flake-file.write-hooks = [
    {
      index = 200;
      program =
        pkgs:
        pkgs.writeShellApplication {
          name = "write-tofu-stacks";
          text =
            stacks
            |> lib.mapAttrsToList (
              _: stack:
              let
                module = stack.${pkgs.stdenv.hostPlatform.system};
              in
              ''
                echo "==> Writing ${module.dir}/main.tf.json..."
                mkdir -p "${module.dir}"
                install -m 644 "${stackJson module}" "${module.dir}/main.tf.json"
              ''
            )
            |> lib.concatStrings;
        };
    }
  ];

  perSystem =
    { pkgs, system, ... }:
    let
      inherit (tofunixFor pkgs) tfx cliPlugins tf-pkg;
    in
    {
      config = lib.mkMerge [
        {
          # Renovate bumps a pin's `version` only; this refreshes its `hash`
          # (the OpenTofu registry's metadata for the version) or, for a pin
          # fetched from registry.terraform.io, each platform's `sha256` (its
          # zip's, as that registry publishes it). Run by rehash-changed-pins
          # for every `datasource=terraform-provider` pin.
          #   rehash-tofu-provider <file> <owner/repo> <version>
          packages.rehash-tofu-provider = pkgs.writeShellApplication {
            name = "rehash-tofu-provider";
            runtimeInputs = [
              pkgs.gnused
              pkgs.gnugrep
              pkgs.curl
              pkgs.jq
            ];
            text = ''
              if [ "$#" -ne 3 ]; then
                echo "usage: rehash-tofu-provider <file> <owner/repo> <version>" >&2
                exit 1
              fi
              file=$1
              dep=$2
              version=$3
              block=$(sed -n "\|depName=$dep\$|,/}/p" "$file")
              if grep -q 'sha256 = ' <<< "$block"; then
                new=
                while read -r platform; do
                  shasum=$(curl -fsS "https://registry.terraform.io/v1/providers/$dep/$version/download/''${platform%_*}/''${platform#*_}" | jq -r .shasum)
                  sed -i "\|depName=$dep\$|,/}/{s|$platform = \"[^\"]*\";|$platform = \"$shasum\";|}" "$file"
                  new="$new $platform:$shasum"
                done < <(sed -n 's/^ *\([a-z0-9]*_[a-z0-9]*\) = ".*/\1/p' <<< "$block")
              else
                expr="let pkgs = import ${pkgs.path} { }; tfx = import ${inputs.tofunix}/lib { inherit pkgs; }; in tfx.fetchProviderSpec { owner = \"''${dep%%/*}\"; repo = \"''${dep#*/}\"; version = \"$version\"; hash = pkgs.lib.fakeHash; }"
                if output=$(nix-build --no-out-link -E "$expr" 2>&1); then
                  echo "$dep@$version: provider spec fetched with a fake hash — unexpected" >&2
                  exit 1
                fi
                new=$(grep -oP 'got:\s+\K\S+' <<< "$output" || true)
                if [ -z "$new" ]; then
                  echo "could not determine the hash of $dep@$version:" >&2
                  echo "$output" >&2
                  exit 1
                fi
                sed -i "\|depName=$dep\$|,/hash = \"/{s|hash = \"[^\"]*\";|hash = \"$new\";|}" "$file"
              fi
              echo "$file: $dep@$version -> $new"
            '';
          };
        }

        {
          packages = lib.mapAttrs (
            app: stack:
            let
              module = stack.${system};
            in
            pkgs.writeShellApplication {
              name = app;
              runtimeInputs = [ pkgs.git ];
              text = ''
                root=$(git rev-parse --show-toplevel)
                # terraform-routeros warns once per field RouterOS returns that its
                # schema lacks ("Field '…' not found in the schema"), on every
                # resource read: one summary line each instead of a full block.
                export TF_CLI_ARGS_plan="-compact-warnings" TF_CLI_ARGS_apply="-compact-warnings"
                # tofunix runs tofu in a temporary copy, keeping .terraform here.
                cd "$root/${module.dir}"
                tofu=${
                  lib.getExe (
                    tfx.mkCli {
                      inherit tf-pkg module;
                      plugins = cliPlugins;
                    }
                  )
                }
                # Init (under a second: the providers come from the Nix store)
                # before every other command, so a fresh checkout or a provider
                # bump never needs a manual one. Its output only shows if it fails.
                # The untracked lock file goes first: tofunix links it into its
                # temporary copy, and tofu replaces that link rather than writing
                # through it, so an existing lock never picks up a new or bumped
                # provider. tofunix copies the fresh one back.
                rm -f .terraform.lock.hcl
                if [ "''${1:-}" != init ]; then
                  if ! log=$("$tofu" init -input=false -upgrade 2>&1); then
                    echo "$log" >&2
                    exit 1
                  fi
                fi
                exec "$tofu" "$@"
              '';
            }
          ) stacks;

          checks.tofu = pkgs.runCommandLocal "tofu-check" { nativeBuildInputs = [ pkgs.diffutils ]; } (
            (
              stacks
              |> lib.mapAttrsToList (
                _: stack:
                let
                  module = stack.${system};
                in
                ''
                  if ! diff -q "${self}/${module.dir}/main.tf.json" "${stackJson module}"; then
                    echo "${module.dir}/main.tf.json is stale — run: nix run .#write-flake" >&2
                    exit 1
                  fi
                ''
              )
              |> lib.concatStrings
            )
            + "touch $out\n"
          );
        }
      ];
    };
}
