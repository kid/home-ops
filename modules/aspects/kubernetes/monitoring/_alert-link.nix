# An alert's link (vmalert's -external.alert.source, relative to -external.url, Grafana): the
# alert dashboard (grafana-operator/dashboards.nix) on its name and its rule's query (`var-promql` or
# `var-logsql`), from the hour before it fired. Fully percent-encoded for the iOS app.
query:
builtins.concatStringsSep "&" [
  "d/alert/alert?orgId=1"
  "var-alertname={{ .Labels.alertname|queryEscape }}"
  query
  "from={{ (.ActiveAt.Add -3600000000000).UnixMilli }}"
  "to=now"
]
