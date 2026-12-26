# Alerts on the API server's audit log (policy in services/k3s/server.nix, shipped by the
# servers' journal collectors as service.name kube-apiserver-audit). LogsQL rules for the
# logs VMAlert (monitoring/victoria-logs/alerting.nix); the group interval is each rule's window.
{ lib, ... }:
let
  audit = "service.name:kube-apiserver-audit";

  rule =
    {
      alert,
      expr,
      summary,
    }:
    {
      inherit alert;
      expr = lib.concatStringsSep " | " ([ audit ] ++ expr);
      labels.severity = "warning";
      annotations.summary = summary;
    };

  # Alert labels can't hold dots.
  renameUser = "rename user.username as user, objectRef.namespace as namespace, objectRef.resource as resource, objectRef.subresource as subresource, objectRef.name as name";
in
{
  den.aspects.kubernetes.default.apiserver.audit.k8s-manifests = _: {
    applications.victoria-logs.resources.vmRules.apiserver-audit = {
      metadata.labels.vmalert = "logs";
      spec.groups = [
        {
          name = "apiserver-audit";
          type = "vlogs";
          interval = "5m";
          # See cilium's policy-denied-flows: aligned timestamps trip vmsingle's cache offset.
          eval_alignment = false;
          rules = [
            (rule {
              # People (OIDC users) exec into pods while debugging; anything else doing it is not.
              # Except kaniop's daily resync, which asks Kanidm whether its domain can be upgraded.
              alert = "KubeExecByNonHuman";
              expr = [
                (lib.concatStringsSep " " [
                  "objectRef.subresource:in(exec,attach,portforward) -user.username:oidc:*"
                  ''-(user.username:="system:serviceaccount:kanidm:kaniop" objectRef.namespace:=kanidm objectRef.subresource:=exec objectRef.name:~"^idm-default-[0-9]+$" requestURI:~"&container=kanidm&command=kanidmd&command=domain&command=upgrade-check$")''
                ])
                renameUser
                "stats by (user, namespace, name, subresource) count() as requests"
              ];
              summary = "{{ $labels.user }} ran {{ $labels.subresource }} on {{ $labels.namespace }}/{{ $labels.name }}";
            })
            (rule {
              # A stolen token probing what it may do.
              alert = "KubeForbiddenRequests";
              expr = [
                "responseStatus.code:403"
                renameUser
                "stats by (user) count() as denied"
                "filter denied:>=10"
              ];
              summary = "{{ $labels.user }} got {{ $value }} forbidden responses from the API in 5m";
            })
            (rule {
              alert = "KubeAnonymousRequest";
              expr = [
                ''user.username:"system:anonymous" responseStatus.code:<400''
                "rename user.username as user"
                "stats by (requestURI) count() as requests"
              ];
              summary = "Anonymous API request to {{ $labels.requestURI }} succeeded";
            })
            (rule {
              # Flux's appliers aren't audited. Controllers that own RBAC, each held to its own
              # objects: the RBAC controller (aggregated roles), k3s's supervisor at startup,
              # flux-operator (Flux's `*-flux-system` roles) and kopiur (its mover bindings).
              alert = "KubeRBACModified";
              expr = [
                (lib.concatStringsSep " " [
                  "objectRef.resource:in(roles,rolebindings,clusterroles,clusterrolebindings) verb:in(create,update,patch,delete)"
                  ''-user.username:in("system:kube-controller-manager","system:k3s-supervisor")''
                  ''-(user.username:="system:serviceaccount:flux-system:flux-operator" objectRef.name:~"-flux-system$")''
                  ''-(user.username:="system:serviceaccount:kopiur-system:kopiur" objectRef.resource:=rolebindings objectRef.name:="kopiur-mover")''
                ])
                renameUser
                "stats by (user, verb, resource, namespace, name) count() as requests"
              ];
              summary = "{{ $labels.user }} {{ $labels.verb }} {{ $labels.resource }} {{ $labels.namespace }}/{{ $labels.name }} outside of Flux";
            })
          ];
        }
      ];
    };
  };
}
