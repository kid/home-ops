# Shared nixidy defaults, injected into every cluster's k8s-manifests scope.
_:
let
  nixidyDefaultsAspect = {
    name = "nixidy/defaults";
    k8s-manifests =
      { cluster, ... }:
      {
        lib,
        config,
        pkgs,
        generators,
        ...
      }:
      let
        appsName = config.nixidy.appOfApps.name;
        childApps = lib.filter (name: name != appsName) config.nixidy.publicApps;
        systemNamespaces = [
          "kube-system"
          "default"
        ];
        # Created here so apps sharing a namespace don't both own it.
        namespacesToCreate =
          config.applications
          |> lib.attrValues
          |> map (app: app.namespace)
          |> lib.filter (ns: !(builtins.elem ns systemNamespaces))
          |> lib.unique;

        # Least restrictive last: a namespace gets the loosest level defined.
        podSecurityLevels = [
          "restricted"
          "baseline"
          "privileged"
        ];
        podSecurityLevel = lib.mkOptionType {
          name = "podSecurityLevel";
          description = "one of ${lib.concatStringsSep ", " podSecurityLevels}";
          check = level: builtins.elem level podSecurityLevels;
          merge =
            _loc: defs:
            let
              levels = map (def: def.value) defs;
            in
            lib.findFirst (level: builtins.elem level levels) null (lib.reverseList podSecurityLevels);
        };

        helmLabels = [
          "app.kubernetes.io/managed-by"
          "app.kubernetes.io/version"
          "helm.sh/chart"
        ];
        stripHelmLabels =
          manifest:
          let
            stripped = lib.kube.removeLabels helmLabels manifest;
          in
          # removeLabels leaves a monitor's selector alone, so it would
          # still select on the labels just removed from its target.
          if
            builtins.elem (manifest.kind or "") [
              "ServiceMonitor"
              "PodMonitor"
            ]
            && stripped ? spec.selector.matchLabels
          then
            lib.updateManyAttrsByPath [
              {
                path = [
                  "spec"
                  "selector"
                  "matchLabels"
                ];
                update = old: removeAttrs old helmLabels;
              }
            ] stripped
          else
            stripped;

        # Flux applies Helm hooks like any object, so only install/upgrade hooks are allowed.
        # Without a TTL a Job stays Complete instead of being recreated every sync.
        hookAnnotations = [
          "helm.sh/hook"
          "helm.sh/hook-weight"
          "helm.sh/hook-delete-policy"
        ];
        installHooks = [
          "pre-install"
          "post-install"
          "pre-upgrade"
          "post-upgrade"
        ];
        unhook =
          manifest:
          let
            hook = manifest.metadata.annotations."helm.sh/hook";
            annotations = removeAttrs manifest.metadata.annotations hookAnnotations;
            plain = manifest // {
              metadata =
                removeAttrs manifest.metadata [ "annotations" ]
                // lib.optionalAttrs (annotations != { }) { inherit annotations; };
            };
          in
          if !(manifest ? metadata.annotations."helm.sh/hook") then
            manifest
          else if !(hook |> lib.splitString "," |> lib.all (h: builtins.elem (lib.trim h) installHooks)) then
            throw "${manifest.kind}/${manifest.metadata.name} is a Helm ${hook} hook: disable it in the chart's values"
          else if manifest.kind == "Job" then
            lib.recursiveUpdate (plain // { spec = removeAttrs plain.spec [ "ttlSecondsAfterFinished" ]; }) {
              metadata.annotations."kustomize.toolkit.fluxcd.io/force" = "Enabled";
            }
          else
            plain;
      in
      {
        options.warnings = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
        };

        options.podSecurity.namespaces = lib.mkOption {
          type = lib.types.attrsOf podSecurityLevel;
          default = { };
          description = ''
            The Pod Security Standards level an app's namespace needs,
            enforced through Pod Security Admission labels on the Namespace
            (restricted when unset). An app whose pods need more sets it next
            to them: hostPath, host namespaces or added capabilities beyond
            baseline's need privileged; root or an NFS volume need baseline.
          '';
        };

        config.applications.${appsName} = {
          resources = {
            applications = lib.mkForce { };

            namespaces = lib.genAttrs namespacesToCreate (
              namespace:
              let
                level = config.podSecurity.namespaces.${namespace} or "restricted";
              in
              {
                metadata.annotations."kustomize.toolkit.fluxcd.io/prune" = "disabled";
                metadata.labels = {
                  "pod-security.kubernetes.io/enforce" = level;
                }
                // lib.optionalAttrs (level != "restricted") {
                  "pod-security.kubernetes.io/warn" = "restricted";
                };
              }
            );

            kustomizations = lib.genAttrs childApps (
              name:
              let
                app = config.applications.${name};
              in
              {
                spec = {
                  path = "./${config.nixidy.target.rootPath}/${app.output.path}";
                  sourceRef = {
                    kind = "GitRepository";
                    name = "flux-system";
                  };
                  interval = "10m";
                  retryInterval = "1m";
                  timeout = "5m";
                  prune = true;
                  wait = true;
                  dependsOn = lib.mkIf (app.flux.dependsOn != [ ]) (
                    app.flux.dependsOn
                    |> lib.unique
                    |> map (dep: {
                      name = dep;
                    })
                  );
                  postBuild = lib.mkIf (app.flux.substituteFrom != [ ]) {
                    substituteFrom = map (secret: {
                      kind = "Secret";
                      name = secret;
                    }) app.flux.substituteFrom;
                  };
                };
              }
            );
          };

          assertions =
            lib.concatMap (
              name:
              map (dep: {
                assertion = builtins.elem dep childApps;
                message = "flux.dependsOn of ${name} names ${dep}, which is not an application";
              }) config.applications.${name}.flux.dependsOn
            ) childApps
            ++ (
              config.podSecurity.namespaces
              |> lib.attrNames
              |> map (namespace: {
                assertion = builtins.elem namespace namespacesToCreate;
                message = "podSecurity.namespaces sets ${namespace}, which is not a namespace the apps create";
              })
            );
        };

        config.nixidy = {
          env = lib.mkDefault cluster.name;
          target = {
            repository = lib.mkDefault cluster.nixidy.repository;
            branch = lib.mkDefault cluster.nixidy.branch;
            rootPath = lib.mkDefault cluster.nixidy.rootPath;
          };
          appOfApps.namespace = "flux-system";
          extraFiles."README.md".text = "Generated by nixidy — do not edit by hand.\n";
          applicationImports = [
            (generators.fromCRDModule {
              name = "flux";
              src = pkgs.fetchFromGitHub {
                owner = "fluxcd";
                repo = "kustomize-controller";
                # renovate: datasource=github-releases depName=fluxcd/kustomize-controller
                rev = "v1.10.2";
                hash = "sha256-YTFo+P+WVJz2rwvoRfx0bnzfbRgBWVPQQrEse+bt2J8=";
              };
              crdFiles = [ "config/crd/bases/kustomize.toolkit.fluxcd.io_kustomizations.yaml" ];
            })
            (
              { lib, ... }:
              {
                options.flux.dependsOn = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = ''
                    Apps whose Kustomization must be Ready before this app's is
                    applied: the ones serving a failurePolicy Fail admission
                    webhook for objects in this app, and external-secrets-config
                    (the store) for an app with ExternalSecrets. CRDs need no
                    entry: the k3s bootstrap applies every app's CRDs first.
                  '';
                };
                options.flux.substituteFrom = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = ''
                    Secrets in flux-system whose keys Flux substitutes for
                    ''${KEY} in this app's manifests at apply time: values that
                    only exist in-cluster and must end up inside another
                    object. Every ''${...} in the app is substituted, so it
                    must not carry any other.
                  '';
                };
              }
            )
          ];
          defaults.helm.transformer = map (manifest: manifest |> stripHelmLabels |> unhook);
        };
      };
  };
in
{
  den.schema.cluster.includes = [ nixidyDefaultsAspect ];
}
