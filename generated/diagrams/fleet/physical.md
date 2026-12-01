# Physical topology

## Cabling

Every cable and Wi-Fi link, by nix-topology
(`modules/flake/topology.nix`): each RouterOS port's `peer`
(`modules/fleet/routeros/`), and the den.devices interfaces
marked `wifi`, which join the CAPsMAN Wi-Fi on their network's
passphrase group whichever access point they roam to.

![Cabling](physical-cabling.svg)

## Networks

The same nodes grouped by network: each VLAN with the
interfaces on it.

![Networks](physical-networks.svg)
