# k3s bootstrap: oneshot services applying the image's baked manifests, in waves.
{ self, den, ... }:
{
  den.aspects.services.k3s.bootstrap = {
    nixos =
      {
        host,
        pkgs,
        ...
      }:
      let
        inherit (host.settings.services.k3s) clusterName;
        inherit (den.clusters.${clusterName}.nixidy) rootPath;
        manifestPath =
          name:
          builtins.path {
            path = self + "/${rootPath}/${name}";
            name = "k3s-${clusterName}-${builtins.replaceStrings [ "/" "." ] [ "-" "-" ] name}";
          };
        ciliumDir = manifestPath "cilium";
        corednsDir = manifestPath "coredns";
        fluxDir = manifestPath "flux-operator";
        certManagerDir = manifestPath "cert-manager";
        certManagerConfigDir = manifestPath "cert-manager-config";
        # Waves 0-1 sweep every app's Namespaces and CRDs.
        allManifestsDir = builtins.path {
          path = self + "/${rootPath}";
          name = "k3s-${clusterName}-all";
        };
        hasCilium = host.hasAspect den.aspects.services.k3s.cilium;
        waitForApi = ''
          echo "Waiting for k3s API server..."
          until kubectl get nodes >/dev/null 2>&1; do
            sleep 5
          done
        '';
        # Skipped once Flux exists: the baked CRDs may be older than Flux's.
        skipOnceFluxRuns = ''
          if kubectl get deployment -n flux-system flux-operator >/dev/null 2>&1; then
            echo "Flux Operator running: Flux manages this cluster, skipping bootstrap."
            exit 0
          fi
        '';
      in
      {
        systemd.services = {
          k3s-bootstrap-namespaces = {
            description = "Bootstrap namespaces for all applications";
            after = [ "k3s.service" ];
            requires = [ "k3s.service" ];
            path = [
              pkgs.kubectl
              pkgs.findutils
            ];
            environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = pkgs.writeShellScript "k3s-bootstrap-namespaces" ''
                set -e
                ${waitForApi}
                ${skipOnceFluxRuns}

                echo "Applying all Namespace resources..."
                declare -a files
                while IFS= read -r f; do files+=("-f" "$f"); done < <(
                  find ${allManifestsDir} -name "Namespace-*.yaml" | sort
                )
                [[ ''${#files[@]} -gt 0 ]] && \
                  kubectl apply --server-side --force-conflicts --field-manager=kustomize-controller "''${files[@]}"

                echo "Namespaces ready."
              '';
            };
            wantedBy = [ "multi-user.target" ];
          };

          k3s-bootstrap-crds = {
            description = "Bootstrap CRDs for all applications";
            after = [
              "k3s.service"
              "k3s-bootstrap-namespaces.service"
            ];
            requires = [
              "k3s.service"
              "k3s-bootstrap-namespaces.service"
            ];
            path = [
              pkgs.kubectl
              pkgs.findutils
            ];
            environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = pkgs.writeShellScript "k3s-bootstrap-crds" ''
                set -e
                ${skipOnceFluxRuns}

                echo "Applying all CRDs..."
                declare -a files
                while IFS= read -r f; do files+=("-f" "$f"); done < <(
                  find ${allManifestsDir} -name "CustomResourceDefinition-*.yaml" | sort
                )
                [[ ''${#files[@]} -gt 0 ]] && \
                  kubectl apply --server-side --force-conflicts --field-manager=kustomize-controller "''${files[@]}"

                echo "Waiting for the Flux Operator CRDs to be established..."
                kubectl wait --for=condition=Established \
                  crd/fluxinstances.fluxcd.controlplane.io \
                  --timeout=60s

                echo "Waiting for cert-manager CRDs to be established..."
                kubectl wait --for=condition=Established \
                  crd/certificates.cert-manager.io \
                  crd/issuers.cert-manager.io \
                  crd/clusterissuers.cert-manager.io \
                  crd/certificaterequests.cert-manager.io \
                  crd/orders.acme.cert-manager.io \
                  crd/challenges.acme.cert-manager.io \
                  --timeout=60s

                echo "Waiting for Gateway API CRDs to be established..."
                kubectl wait --for=condition=Established \
                  crd/gatewayclasses.gateway.networking.k8s.io \
                  crd/gateways.gateway.networking.k8s.io \
                  crd/httproutes.gateway.networking.k8s.io \
                  crd/grpcroutes.gateway.networking.k8s.io \
                  crd/referencegrants.gateway.networking.k8s.io \
                  crd/backendtlspolicies.gateway.networking.k8s.io \
                  --timeout=60s

                echo "CRDs ready."
              '';
            };
            wantedBy = [ "multi-user.target" ];
          };

          k3s-bootstrap-cilium = {
            description = "Bootstrap Cilium CNI";
            after = [
              "k3s.service"
              "k3s-bootstrap-crds.service"
            ];
            requires = [
              "k3s.service"
              "k3s-bootstrap-crds.service"
            ];
            path = [
              pkgs.kubectl
              pkgs.findutils
            ];
            environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = pkgs.writeShellScript "k3s-bootstrap-cilium" (
                if !hasCilium then
                  ''
                    echo "This host has no den.aspects.services.k3s.cilium — Cilium isn't its CNI, skipping bootstrap."
                  ''
                else
                  ''
                    set -e

                    if kubectl get daemonset -n kube-system cilium >/dev/null 2>&1; then
                      echo "Cilium already installed, skipping bootstrap."
                      exit 0
                    fi

                    echo "Applying Cilium core manifests..."
                    declare -a core_files
                    while IFS= read -r f; do core_files+=("-f" "$f"); done < <(
                      find ${ciliumDir} -name "*.yaml" ! -name "Cilium*.yaml" | sort
                    )
                    [[ ''${#core_files[@]} -gt 0 ]] && \
                      kubectl apply --server-side --force-conflicts --field-manager=kustomize-controller "''${core_files[@]}"

                    echo "Waiting for Cilium DaemonSet to be ready..."
                    kubectl rollout status -n kube-system daemonset/cilium --timeout=300s

                    echo "Waiting for Cilium operator to be ready..."
                    kubectl rollout status -n kube-system deployment/cilium-operator --timeout=120s

                    echo "Waiting for Cilium CRDs to be established..."
                    until kubectl get crd ciliumloadbalancerippools.cilium.io >/dev/null 2>&1; do
                      sleep 5
                    done
                    kubectl wait --for=condition=Established \
                      crd/ciliumloadbalancerippools.cilium.io \
                      crd/ciliumbgpclusterconfigs.cilium.io \
                      crd/ciliumbgppeerconfigs.cilium.io \
                      crd/ciliumbgpadvertisements.cilium.io \
                      --timeout=60s

                    echo "Applying Cilium custom resources..."
                    declare -a cr_files
                    while IFS= read -r f; do cr_files+=("-f" "$f"); done < <(
                      find ${ciliumDir} -name "Cilium*.yaml" | sort
                    )
                    [[ ''${#cr_files[@]} -gt 0 ]] && \
                      kubectl apply --server-side --force-conflicts --field-manager=kustomize-controller "''${cr_files[@]}"

                    echo "Cilium bootstrap complete."
                  ''
              );
            };
            wantedBy = [ "multi-user.target" ];
          };

          k3s-bootstrap-coredns = {
            description = "Bootstrap CoreDNS cluster DNS";
            after = [
              "k3s.service"
              "k3s-bootstrap-cilium.service"
            ];
            requires = [
              "k3s.service"
              "k3s-bootstrap-cilium.service"
            ];
            path = [ pkgs.kubectl ];
            environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = pkgs.writeShellScript "k3s-bootstrap-coredns" ''
                set -e

                if kubectl get deployment -n kube-system coredns >/dev/null 2>&1; then
                  echo "CoreDNS already installed, skipping bootstrap."
                  exit 0
                fi

                echo "Applying CoreDNS manifests..."
                kubectl apply \
                  --server-side --force-conflicts --field-manager=kustomize-controller \
                  -f ${corednsDir}

                echo "Waiting for CoreDNS deployment to be ready..."
                kubectl rollout status -n kube-system deployment/coredns --timeout=120s

                echo "CoreDNS bootstrap complete."
              '';
            };
            wantedBy = [ "multi-user.target" ];
          };

          k3s-bootstrap-cert-manager = {
            description = "Bootstrap cert-manager and the cluster CA";
            after = [
              "k3s.service"
              "k3s-bootstrap-coredns.service"
              "k3s-cluster-ca-seed.service"
            ];
            requires = [
              "k3s.service"
              "k3s-bootstrap-coredns.service"
              "k3s-cluster-ca-seed.service"
            ];
            path = [
              pkgs.kubectl
              pkgs.findutils
            ];
            environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = pkgs.writeShellScript "k3s-bootstrap-cert-manager" ''
                set -e

                if kubectl get deployment -n cert-manager cert-manager >/dev/null 2>&1; then
                  echo "cert-manager already installed, skipping bootstrap."
                  exit 0
                fi

                echo "Applying cert-manager core manifests..."
                kubectl apply \
                  --server-side --force-conflicts --field-manager=kustomize-controller \
                  -f ${certManagerDir}

                echo "Waiting for cert-manager rollout..."
                kubectl rollout status -n cert-manager deployment/cert-manager --timeout=120s
                kubectl rollout status -n cert-manager deployment/cert-manager-webhook --timeout=120s
                kubectl rollout status -n cert-manager deployment/cert-manager-cainjector --timeout=120s

                echo "Applying the cluster issuers..."
                declare -a issuer_files
                while IFS= read -r f; do issuer_files+=("-f" "$f"); done < <(
                  find ${certManagerConfigDir} -name "ClusterIssuer-*.yaml" | sort
                )
                [[ ''${#issuer_files[@]} -gt 0 ]] && \
                  kubectl apply --server-side --force-conflicts --field-manager=kustomize-controller "''${issuer_files[@]}"

                echo "Waiting for the cluster CA issuer..."
                kubectl wait --for=condition=Ready clusterissuer/cluster-ca --timeout=60s

                echo "cert-manager bootstrap complete."
              '';
            };
            wantedBy = [ "multi-user.target" ];
          };

          k3s-bootstrap-flux = {
            description = "Bootstrap the Flux Operator and hand off to GitOps";
            after = [
              "k3s.service"
              "k3s-bootstrap-cert-manager.service"
            ];
            requires = [
              "k3s.service"
              "k3s-bootstrap-cert-manager.service"
            ];
            path = [ pkgs.kubectl ];
            environment.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
            serviceConfig = {
              Type = "oneshot";
              RemainAfterExit = true;
              ExecStart = pkgs.writeShellScript "k3s-bootstrap-flux" ''
                set -e

                if kubectl get deployment -n flux-system flux-operator >/dev/null 2>&1; then
                  echo "Flux Operator already installed, skipping bootstrap."
                  exit 0
                fi

                echo "Applying the Flux Operator and its FluxInstance..."
                kubectl apply \
                  --server-side --force-conflicts --field-manager=kustomize-controller \
                  -f ${fluxDir}

                echo "Waiting for the Flux Operator rollout..."
                kubectl rollout status -n flux-system deployment/flux-operator --timeout=300s

                echo "Waiting for the FluxInstance to install Flux and its root sync..."
                kubectl wait --for=condition=Ready fluxinstance/flux -n flux-system --timeout=600s

                echo "Bootstrap complete — Flux is now managing all applications from git."
              '';
            };
            wantedBy = [ "multi-user.target" ];
          };
        };
      };
  };
}
