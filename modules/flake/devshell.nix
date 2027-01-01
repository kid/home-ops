# Development shell.
_: {
  perSystem =
    {
      config,
      pkgs,
      inputs',
      ...
    }:
    {
      devShells.default = pkgs.mkShell {
        packages =
          with pkgs;
          [
            watch
            just
            yq
            gum
            expect
            age
            sops
            ssh-to-age
            openssh
            opentofu
            tofu-ls
            secretspec

            go
            gotestsum

            talhelper
            talosctl
            kubectl
            kubernetes-helm
            cilium-cli
            kustomize
            kustomize-sops
            kubectx
            fluxcd
            fluxcd-operator
            fluxcd-operator-mcp
            mcp-grafana
            helmfile
            kubevirt
            nodejs
            python3
            kubelogin-oidc
            nh

            nil
            nixd
            ipmitool
          ]
          ++ [
            inputs'.nixhelm.packages.helmupdater
            inputs'.colmena.packages.colmena
          ];

        inputsFrom = [ config.treefmt.build.devShell ];
      };
    };
}
