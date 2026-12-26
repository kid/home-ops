# Typed nixidy options for Gateway API resources, read from the Envoy Gateway
# chart that installs the CRDs.
_: {
  den.aspects.kubernetes.envoy-gateway-system.envoy-gateway.gateway-api-crds.k8s-manifests =
    { charts, generators, ... }:
    {
      nixidy.applicationImports = [
        (generators.fromCRDModule {
          name = "gateway-api";
          src = charts.envoyproxy.gateway-helm;
          crdFiles = [ "charts/crds/crds/gatewayapi-crds.yaml" ];
          kindFilter = [
            "Gateway"
            "HTTPRoute"
            "GRPCRoute"
            "BackendTLSPolicy"
            "GatewayClass"
            "TLSRoute"
            "ReferenceGrant"
          ];
        })
      ];
    };
}
