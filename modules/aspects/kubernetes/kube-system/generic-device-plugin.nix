# Advertises host devices as extended resources (devic.es/<name>).
# udev makes the render node 0666, so non-root Plex needs no render group.
_: {
  den.aspects.kubernetes.kube-system.generic-device-plugin.k8s-manifests =
    { charts, cluster, ... }:
    {
      applications.generic-device-plugin = {
        # The chart hard-codes it, and system-node-critical is only admitted there.
        namespace = "kube-system";

        resources.ciliumNetworkPolicies = with cluster.methods.netpol; {
          generic-device-plugin = mkPolicy { "app.kubernetes.io/name" = "generic-device-plugin"; } {
            ingress = [ (scrapeIngress [ 8080 ]) ];
          };
        };

        helm.releases.generic-device-plugin = {
          chart = charts.squat.generic-device-plugin;
          values = {
            image = {
              # renovate: datasource=docker depName=docker.io/squat/generic-device-plugin
              tag = "0.3.0@sha256:6c3365006b4319e95ee76fd3bf0fab3230262843d4b6643575533b407756c598";
              pullPolicy = "IfNotPresent";
            };
            serviceAccount.automount = false;
            devices = [
              {
                name = "intel-gpu";
                groups = [
                  {
                    count = 2;
                    paths = [
                      {
                        path = "/dev/dri/by-path/pci-0000:00:02.0-render";
                        mountPath = "/dev/dri/renderD128";
                      }
                    ];
                  }
                ];
              }
            ];
          };
        };
      };
    };
}
