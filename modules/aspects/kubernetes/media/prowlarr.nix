# Prowlarr, the indexer manager the *arr apps search through.
_:
let
  # renovate: datasource=docker depName=ghcr.io/home-operations/prowlarr
  tag = "3.2.0.5840@sha256:736df3c558c88ead5bcb132e7325855c58434ff3254a9dbc514a3501788a7a3c";
in
{
  den.aspects.kubernetes.media.prowlarr.generated-secrets = { cluster, ... }: [
    (cluster.methods.mkMediaApiKey "prowlarr")
  ];

  den.aspects.kubernetes.media.prowlarr.k8s-manifests =
    { cluster, ... }:
    cluster.methods.mkMediaApp {
      name = "prowlarr";
      inherit tag;
      port = 9696;
      uid = 1000;
    };
}
