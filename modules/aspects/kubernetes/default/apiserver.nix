# The API server on its own BGP-advertised LoadBalancer IP. k3s runs it in-process, so a
# hostNetwork DaemonSet on the control-plane nodes stands in, ready when its /readyz is.
_:
let
  clientId = "kube_login";
  name = "kube-api";
  labels."app.kubernetes.io/name" = name;
  # renovate: datasource=docker depName=docker.io/curlimages/curl
  tag = "8.24.0@sha256:7e4453d5b75226300a567e6b7b865d8c0da503d1550bbf5cd57849d69c8d9d4c";
in
{
  den.clusterMethods.kubeLogin =
    { methods, ... }:
    {
      inherit clientId;
      group = "admins";
      issuerUrl = methods.kanidm.issuer clientId;
      server = methods.mkAppHostname "kube";
    };

  den.aspects.kubernetes.default.apiserver.k8s-manifests =
    { cluster, ... }:
    let
      hostname = cluster.methods.kubeLogin.server;
    in
    {
      applications.apiserver = {
        namespace = "default";
        flux.dependsOn = [ "kaniop" ];

        resources.services.${name} = {
          metadata.annotations = {
            "external-dns.kubernetes.io/hostname" = hostname;
          }
          // cluster.methods.lbIpamAnnotations name;
          spec = {
            type = "LoadBalancer";
            externalTrafficPolicy = "Local";
            selector = labels;
            ports = [
              {
                name = "https";
                port = 6443;
                targetPort = 6443;
                protocol = "TCP";
              }
            ];
          };
        };

        resources.daemonSets.${name}.spec = {
          selector.matchLabels = labels;
          template = {
            metadata = { inherit labels; };
            spec = {
              hostNetwork = true;
              nodeSelector."node-role.kubernetes.io/control-plane" = "true";
              tolerations = [ { operator = "Exists"; } ];
              priorityClassName = "system-node-critical";
              # /readyz needs an authenticated user; k3s refuses anonymous requests.
              automountServiceAccountToken = true;
              securityContext = {
                runAsNonRoot = true;
                # The image's curl_user, by name only: runAsNonRoot needs a number.
                runAsUser = 100;
                runAsGroup = 101;
                seccompProfile.type = "RuntimeDefault";
              };
              containers.${name} = {
                image = "docker.io/curlimages/curl:${tag}";
                command = [
                  "sleep"
                  "infinity"
                ];
                readinessProbe = {
                  exec.command = [
                    "sh"
                    "-c"
                    ''curl -fsk --max-time 2 -H "Authorization: Bearer $(cat /var/run/secrets/kubernetes.io/serviceaccount/token)" https://127.0.0.1:6443/readyz''
                  ];
                  periodSeconds = 5;
                  timeoutSeconds = 3;
                  failureThreshold = 2;
                };
                resources = {
                  requests = {
                    cpu = "5m";
                    memory = "8Mi";
                  };
                  limits.memory = "32Mi";
                };
                securityContext = {
                  allowPrivilegeEscalation = false;
                  readOnlyRootFilesystem = true;
                  capabilities.drop = [ "ALL" ];
                };
              };
            };
          };
        };

        # Public: kubelogin redirects to localhost. kanidmName: Kubernetes names can't hold an underscore.
        resources.kanidmOAuth2Clients.kube-login.spec = {
          kanidmRef = cluster.methods.kanidm.ref;
          kanidmName = cluster.methods.kubeLogin.clientId;
          displayname = "Kubernetes";
          public = true;
          allowLocalhostRedirect = true;
          origin = "http://localhost:8000";
          redirectUrl = [
            "http://localhost:8000"
            "http://localhost:18000"
          ];
          # preferred_username is the short name.
          preferShortUsername = true;
          scopeMap = [
            {
              group = cluster.methods.kubeLogin.group;
              scopes = [
                "openid"
                "profile"
                "email"
                "groups_name"
              ];
            }
          ];
        };

        # kube-apiserver adds no groups prefix, so this is the group name as Kanidm sends it.
        resources.clusterRoleBindings.oidc-admins = {
          roleRef = {
            apiGroup = "rbac.authorization.k8s.io";
            kind = "ClusterRole";
            name = "cluster-admin";
          };
          subjects = [
            {
              apiGroup = "rbac.authorization.k8s.io";
              kind = "Group";
              name = cluster.methods.kubeLogin.group;
            }
          ];
        };
      };
    };
}
