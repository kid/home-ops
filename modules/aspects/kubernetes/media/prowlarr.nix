# Prowlarr, the indexer manager the *arr apps search through.
_:
let
  # renovate: datasource=docker depName=ghcr.io/home-operations/prowlarr
  tag = "3.2.1.5871@sha256:7c632a95c5a5d131c7df5a448eb022b7d4c0634836bea2196efae24fbdce16dc";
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
