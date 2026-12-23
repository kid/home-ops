# "tofu" class: OpenTofu resources an aspect needs outside NixOS and the
# cluster's manifests, collected into one root module per owning entity.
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

  # Blocks tofunix has no options for, passed through to main.tf.json as written.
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
        warnings = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
        };
      };
      config = {
        final = lib.filterAttrs (_: v: v != { } && v != [ ]) {
          inherit (config) module moved import;
        };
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
        # Pretty-printed so a diagnostic quotes its own line rather than the whole file.
        finalPackage = lib.mkForce (
          pkgs.runCommandLocal "main.tf.json" { nativeBuildInputs = [ pkgs.jq ]; } ''
            jq --sort-keys . ${pkgs.writeText "main.tf.raw.json" config.finalJson} > $out
          ''
        );
      };
    };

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
              ;
            registry = pin.registry or null;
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
      # Unlike nixpkgs' opentofu.withPlugins, keeps each provider under its own registry.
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

  instantiateStack =
    {
      name,
      path,
      dependsOn,
    }:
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
              inherit dir dependsOn;
            }
          )
        );
    };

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
        inherit (cluster.tofu) dependsOn;
      })
    ];

  den.policies.routeros-device-to-tofu =
    { routerosDevice, ... }:
    [
      (instantiateStack {
        name = "${routerosDevice.name}-tofu";
        path = "routeros/${routerosDevice.name}";
        inherit (routerosDevice.tofu) dependsOn;
      })
    ];

  den.policies.tofu-stack-to-tofu =
    { tofuStack, ... }:
    [
      (instantiateStack {
        name = "${tofuStack.name}-tofu";
        path = tofuStack.name;
        inherit (tofuStack.tofu) dependsOn;
      })
    ];

  den.schema.cluster.includes = [ den.policies.cluster-to-tofu ];
  den.schema.routerosDevice.includes = [ den.policies.routeros-device-to-tofu ];
  den.schema.tofuStack.includes = [ den.policies.tofu-stack-to-tofu ];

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

      stackApps = lib.mapAttrs (
        app: stack:
        let
          module = stack.${system};
        in
        pkgs.writeShellApplication {
          name = app;
          runtimeInputs = [ pkgs.git ];
          text = ''
            root=$(git rev-parse --show-toplevel)
            # terraform-routeros warns once per unknown field on every resource read.
            export TF_CLI_ARGS_plan="-compact-warnings" TF_CLI_ARGS_apply="-compact-warnings"
            cd "$root/${module.dir}"
            tofu=${
              lib.getExe (
                tfx.mkCli {
                  inherit tf-pkg module;
                  plugins = cliPlugins;
                }
              )
            }
            # tofu replaces tofunix's lock symlink rather than writing through it,
            # so an existing lock never picks up a new or bumped provider.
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

      # Stack keys, each after the stacks its `tofu.dependsOn` names.
      stackOrder =
        let
          keys = builtins.attrNames (config.flake.tofuStacks or { });
          dependsOn = key: config.flake.tofuStacks.${key}.${system}.dependsOn;
          unknown =
            keys
            |> lib.concatMap (
              key: dependsOn key |> lib.filter (dep: !lib.elem dep keys) |> map (dep: "${key} -> ${dep}")
            );
          sorted = lib.toposort (a: b: lib.elem a (dependsOn b)) keys;
        in
        if unknown != [ ] then
          throw "tofu.dependsOn names unknown stacks: ${lib.concatStringsSep ", " unknown}"
        else if sorted ? cycle then
          throw "tofu.dependsOn cycle: ${lib.concatStringsSep " -> " sorted.cycle}"
        else
          sorted.result;
    in
    {
      config = lib.mkMerge [
        {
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
          packages = stackApps // {
            tofu-all = pkgs.writeShellApplication {
              name = "tofu-all";
              text =
                stackOrder
                |> map (key: ''
                  echo "==> ${key}" >&2
                  ${lib.getExe stackApps."tofu-${key}"} "$@"
                '')
                |> lib.concatStrings;
            };
          };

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
