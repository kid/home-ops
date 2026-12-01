# nix-topology's network view of the fleet, an SVG
# (`nix build .#topology.<system>.config.output`, its network.svg; the
# main.svg cabling view goes unused), rendered into generated/diagrams/ by
# modules/flake/diagrams.nix. Its NixOS module
# (imported by den.aspects.base) contributes each host's node and services;
# every interface, cable and network comes from the inventory instead:
# den.devices (a `wifi` interface joins the CAPsMAN Wi-Fi, an `accessPoint`
# radiates it), each RouterOS device's ethernet ports (their `peer`) and
# VLANs, and den.fleet.networks.
#
# Each VLAN is its own interface, so no interface carries more than one
# network: nix-topology keeps one of them at random otherwise. Trunk ports
# get no network.
{
  den,
  inputs,
  lib,
  self,
  ...
}:
let
  inherit (den.fleet) networks;

  # den.devices interfaces are named after their network, as
  # den.aspects.base.network names a host's VLANs.
  interfaceId = i: lib.toLower i.network;

  vlanNetwork =
    id:
    networks
    |> lib.filterAttrs (_: net: net.vlanId == id)
    |> lib.attrNames
    |> lib.head;

  routerosInputs = name: den.routerosDevices.${name}.aspect.routerosInputs;
  capsmanControllers =
    den.routerosDevices |> lib.attrNames |> lib.filter (name: routerosInputs name ? capsman);
  accessPoints = den.devices |> lib.filterAttrs (_: d: d.accessPoint) |> lib.attrNames;

  # A peer without an interface is a den.devices entry's first wired NIC.
  peerInterface =
    peer:
    peer.interface or (
      (den.devices.${peer.node}
        or (throw "peer ${peer.node}: not in den.devices, so the peer must name its interface")
      ).interfaces
      |> lib.findFirst (i: !i.tagged && !i.wifi) (throw "peer ${peer.node}: has no wired interface")
      |> interfaceId
    );

  # The NICs that RouterOS ports' peers name on a device. A NIC carrying
  # only tagged VLANs (an access point's trunk) has no den.devices
  # interface of its own.
  peeredNics =
    name:
    den.routerosDevices
    |> lib.attrNames
    |> lib.concatMap (
      router: (routerosInputs router).base.inputs.ethernet_interfaces or { } |> lib.attrValues
    )
    |> lib.filter (port: (port.peer.node or null) == name && port.peer ? interface)
    |> map (port: lib.nameValuePair port.peer.interface { type = "ethernet"; })
    |> lib.listToAttrs;

  withoutPrefix = address: lib.head (lib.splitString "/" address);

  routerosNode =
    name:
    let
      inherit ((routerosInputs name).base) inputs;
      ports = inputs.ethernet_interfaces or { };
      addressesOf =
        interface:
        lib.optional ((inputs.ip_addresses or { }) ? ${interface}) (
          withoutPrefix inputs.ip_addresses.${interface}
        );
      isRouter = ports |> lib.attrValues |> lib.any (port: lib.elem "WAN" (port.interface_lists or [ ]));
    in
    {
      deviceType = if isRouter then "router" else "switch";
      hardware.info = "RouterOS";
      interfaces =
        lib.mapAttrs (
          port: p:
          {
            type = if lib.hasPrefix "sfp" port then "fiber-duplex" else "ethernet";
            addresses = addressesOf port;
            # A switch's interfaces otherwise all share one network, as on
            # an unmanaged switch; these are VLAN-aware.
            sharesNetworkWith = [ ];
            physicalConnections = lib.optional (p ? peer) {
              inherit (p.peer) node;
              interface = peerInterface p.peer;
            };
          }
          // lib.optionalAttrs ((p.untagged or null) != null && (p.tagged or [ ]) == [ ]) {
            network = vlanNetwork p.untagged;
          }
        ) ports
        // lib.mapAttrs (vlan: _: {
          virtual = true;
          type = "vlan";
          network = vlan;
          addresses = addressesOf vlan;
          sharesNetworkWith = [ ];
        }) (inputs.vlans or { });
    };

  deviceNode =
    name: device:
    {
      interfaces =
        device.interfaces
        |> map (
          i:
          lib.nameValuePair (interfaceId i) (
            {
              inherit (i) network mac;
              addresses = [ i.address ];
            }
            // lib.optionalAttrs i.tagged {
              virtual = true;
              type = "vlan";
            }
            // lib.optionalAttrs i.wifi {
              type = "wifi";
              physicalConnections = [
                {
                  node = "wifi";
                  interface = i.network;
                }
              ];
            }
          )
        )
        |> lib.listToAttrs
        |> lib.recursiveUpdate (peeredNics name)
        |> lib.recursiveUpdate (
          lib.optionalAttrs device.accessPoint {
            wifi = {
              type = "wifi";
              physicalConnections = [
                {
                  node = "wifi";
                  interface = name;
                }
              ];
            };
          }
        );
    }
    # NixOS hosts get theirs from nix-topology's NixOS module.
    // lib.optionalAttrs (!den.hosts.x86_64-linux ? ${name}) { deviceType = "device"; };

  topologyModule =
    { config, ... }:
    {
      networks = lib.mapAttrs (_: net: {
        name = "${net.name} (VLAN ${toString net.vlanId})";
        cidrv4 = net.cidr;
      }) networks;

      nodes = lib.mkMerge [
        (
          den.devices |> lib.filterAttrs (name: _: !den.routerosDevices ? ${name}) |> lib.mapAttrs deviceNode
        )
        (den.routerosDevices |> lib.mapAttrs (name: _: routerosNode name))
        {
          internet = config.lib.topology.mkInternet { };

          # The Wi-Fi its controllers' CAPsMAN provisions: an interface per
          # passphrase group (each one VLAN), joined by the clients on it
          # wherever they roam, and one per access point radiating it.
          wifi = lib.mkIf (capsmanControllers != [ ]) {
            name = "Wi-Fi";
            deviceType = "device";
            icon = "interfaces.wifi";
            hardware.info = "CAPsMAN on ${lib.concatStringsSep ", " capsmanControllers}";
            interfaces =
              capsmanControllers
              |> map (name: (routerosInputs name).capsman.inputs.passphrase_groups or { })
              |> lib.foldl' (a: b: a // b) { }
              |> lib.mapAttrs (
                network: _: {
                  type = "wifi";
                  inherit network;
                }
              )
              |> lib.recursiveUpdate (
                lib.genAttrs accessPoints (_: {
                  type = "wifi";
                })
              );
          };
        }
      ];
    };
in
{
  imports = [ inputs.nix-topology.flakeModule ];

  flake-file.inputs.nix-topology = {
    url = "github:oddlama/nix-topology";
    inputs.nixpkgs.follows = "nixpkgs";
    inputs.flake-parts.follows = "flake-parts";
  };

  perSystem = _: {
    topology = {
      # test-vm is a throwaway QEMU guest, on no network.
      nixosConfigurations = removeAttrs self.nixosConfigurations [ "test-vm" ];
      modules = [ topologyModule ];
    };
  };
}
