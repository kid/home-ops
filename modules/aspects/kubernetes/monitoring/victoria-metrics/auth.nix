# Login alerts from the logs: failed logins (sudo, SSH, Kanidm, RouterOS) and
# successful ones from outside the networks admins log in from. LogsQL alerting
# rules, for the logs VMAlert (logs.nix); each group's interval is its window.
{ config, lib, ... }:
let
  inherit (config.den.fleet) networks;

  wireguardPeers =
    config.den.routerosDevices
    |> lib.attrValues
    |> lib.concatMap (d: lib.attrValues (d.aspect.routerosInputs.wireguard.inputs.peers or { }))
    |> map (p: "${p.address}/32");

  # Fleet hosts with a leg on Management (vulkan): not the switches, APs or IPMI there.
  hostNames = config.den.hosts |> lib.attrValues |> lib.concatMap lib.attrNames;
  managementHosts =
    config.den.devices
    |> lib.filterAttrs (name: _: lib.elem name hostNames)
    |> lib.attrValues
    |> lib.concatMap (d: d.interfaces)
    |> lib.filter (i: i.network == "Management")
    |> map (i: "${networks.Management.methods.host i.hostNum}/32");

  # Where people log in from: the trusted LAN, the VPN peers and the hosts on Management.
  adminSources = [ networks.Trusted.cidr ] ++ wireguardPeers ++ managementHosts;

  # A LogsQL filter matching `field` inside any of `cidrs`.
  inRanges =
    field: cidrs:
    cidrs
    |> map (cidr: ''${field}:ipv4_range("${cidr}")'')
    |> lib.concatStringsSep " OR "
    |> (f: "(${f})");

  users = lib.attrNames config.den.users.registry;

  rule =
    {
      alert,
      expr,
      summary,
    }:
    {
      inherit alert;
      expr = lib.concatStringsSep " | " expr;
      labels.severity = "warning";
      annotations.summary = summary;
    };
in
{
  den.aspects.kubernetes.monitoring.victoria-metrics.auth.k8s-manifests = _: {
    applications.victoria-metrics.resources.vmRules.auth-alerts = {
      metadata.labels.vmalert = "logs";
      spec.groups = [
        {
          name = "auth-alerts";
          type = "vlogs";
          interval = "5m";
          # See cilium's policy-denied-flows: aligned timestamps trip vmsingle's cache offset.
          eval_alignment = false;
          rules = [
            (rule {
              alert = "SudoAuthFailures";
              expr = [
                ''service.name:sudo ("incorrect password" OR "NOT in sudoers" OR "authentication failure")''
                "rename host.name as host | stats by (host) count() as failures"
                "filter failures:>=3"
              ];
              summary = "{{ $labels.host }}: {{ $value }} failed sudo attempts in 5m";
            })
            (rule {
              # Root-run sudo logs `by (uid=0)`, with no user name.
              alert = "SudoByUnknownUser";
              expr = [
                ''service.name:sudo "session opened for user"''
                "extract \"by <invoker>(uid=\""
                ''filter -invoker:in(${lib.concatStringsSep "," users}) -invoker:""''
                "rename host.name as host | stats by (host, invoker) count() as sessions"
              ];
              summary = "{{ $labels.host }}: sudo by {{ $labels.invoker }}, who isn't a fleet user";
            })
            (rule {
              alert = "SshAuthFailures";
              expr = [
                ''service.name:~"^sshd" ("Failed password" OR "Failed publickey" OR "Invalid user" OR "maximum authentication attempts")''
                "rename host.name as host | stats by (host) count() as failures"
              ];
              summary = "{{ $labels.host }}: {{ $value }} failed SSH logins in 5m";
            })
            (rule {
              alert = "SshLoginFromUnexpectedSource";
              expr = [
                ''service.name:~"^sshd" "Accepted"''
                "extract \"Accepted <method> for <user> from <source> port\""
                "filter -${inRanges "source" adminSources}"
                "rename host.name as host | stats by (host, user, source) count() as logins"
              ];
              summary = "{{ $labels.host }}: SSH login as {{ $labels.user }} from {{ $labels.source }}, outside the trusted LAN and VPN";
            })
            (rule {
              alert = "KanidmAuthDenied";
              expr = [
                ''k8s.container.name:kanidm "Auth result: Denied"''
                "stats count() as denied"
                "filter denied:>=3"
              ];
              summary = "Kanidm denied {{ $value }} logins in 5m";
            })
            (rule {
              alert = "RouterOSLoginFailures";
              expr = [
                ''service.name:routeros "login failure"''
                "rename host.name as host | stats by (host) count() as failures"
              ];
              summary = "{{ $labels.host }}: {{ $value }} failed logins in 5m";
            })
            (rule {
              # Service users (external-dns, mktxp) come from the k3s nodes, over the API only.
              alert = "RouterOSLoginFromUnexpectedSource";
              expr = [
                ''service.name:routeros "logged in from"''
                "extract \"user <user> logged in from <source> via <via>\""
                "filter -${inRanges "source" adminSources} -(via:in(api,rest-api) ${
                  inRanges "source" [ networks.K3s.cidr ]
                })"
                "rename host.name as host | stats by (host, user, source, via) count() as logins"
              ];
              summary = "{{ $labels.host }}: {{ $labels.user }} logged in from {{ $labels.source }} via {{ $labels.via }}";
            })
          ];
        }
      ];
    };
  };
}
