# RouterOS bootstrap

How a RouterOS device goes from an empty configuration to its tofu stack: a new device, a replaced one, or one whose configuration is beyond repair. The device's stack (`routeros-<device>`) owns its whole configuration afterwards.

## What the bootstrap does

After `/system reset-configuration no-defaults=yes`, a device has no address and no users but `admin`. Its `bootstrap.rsc`, run by the reset, sets admin's password and brings up only what tofu needs to reach the device. The stack's first apply then imports those objects, so nothing is created twice.

The bootstrap path depends on the device's `routerosInputs.base` inputs:

|Device|Path|bootstrap.rsc creates|Bootstrap address|
|---|---|---|---|
|rb5009|its OOB port, `ether7`|`192.168.88.1/24` on `ether7`|`192.168.88.1`|
|crs320|its OOB port, `ether17`|`192.168.88.1/24` on `ether17`, the default route via `10.99.0.1`|`192.168.88.1`|
|capxr0, capxr1|the Management VLAN, tagged on its trunk `ether1`|`bridge1` with VLAN filtering, the VLAN 99 entry, the `Management` VLAN interface and address, the default route via `10.99.0.1`|`10.99.0.10`, `10.99.0.11`|

> **The OOB path (rb5009, crs320) has not run on hardware yet.** Only the cAPs' in-band path has: capxr0 and capxr1, December 2026. The OOB rows above and the OOB steps below come from the generated scripts and the provider configuration. Expect surprises the first time, in particular from crs320's default route via `10.99.0.1`: it stays inactive until the bootstrap apply creates crs320's Management VLAN and address.

- A device with one OOB port (not a bridge port, in the `MANAGEMENT` interface list, with an address) uses it. Any other device uses its management VLAN, on the one bridge port that carries it tagged. A device that matches neither fails evaluation.
- The default route comes from the device's `gateway` input; rb5009 has none, its route comes from the WAN.
- The script wraps its commands in `:do { } on-error={ }` and removes itself afterwards, also when a command fails: the file holds admin's password.

`nix run .#routeros-bootstrap <device>` builds the script, fills in admin's password from the device's `op_item_routeros` (`RouterOS - user - kid`), and uploads it with `scp`. The password is never in the Nix store.

## Before you start

- **Declared device.** `modules/fleet/routeros/<device>.nix` exists (cAPs: `capxrN.nix` calls `_cap.nix`), and `nix run .#write-flake` has written `generated/stacks/routeros/<device>/`.
- **1Password.** Vault `home-ops` has `RouterOS - user - <user>` for each user admitted to RouterOS. The provider logs in with `RouterOS - user - kid`.
- **RouterOS.** The device runs the same RouterOS version as rb5009. cAPs also need the `wifi-qcom` package, which a reset keeps.
- **Impact.** Know what goes down with the device:
    - **rb5009:** routing, DHCP, DNS, Wi-Fi and the internet, for everything.
    - **crs320:** every wired host behind it (node1, vulkan, the IPMI and KVM ports) and its uplink path between rb5009 and those hosts.
    - **A cAP:** only its Wi-Fi. The other cAP keeps serving.
- **OOB devices (rb5009, crs320), not yet run on hardware.** You run tofu from a laptop cabled to the OOB port, with a static address in `192.168.88.0/24` (for example `192.168.88.2/24`): the bootstrap adds no DHCP server. The laptop also needs its own internet uplink (for example a phone), for 1Password and the tofu state in R2. For rb5009 that uplink is mandatory, because the reset takes the internet down.

## Procedure

1. **Save the current configuration**, when the device is still reachable:

    ```
    /export show-sensitive file=pre-reset
    ```

    Copy `pre-reset.rsc` off the device. It is for reference only: the stack, not the export, is what restores the device.

2. **Upload the script.** As the fleet user, for a managed device:

    ```sh
    nix run .#routeros-bootstrap <device>
    ```

    For a device not yet managed (new, or still on its old configuration), log in as `admin`. `scp` asks for admin's current password:

    ```sh
    nix run .#routeros-bootstrap <device> admin
    ```

3. **Reset the device.** From its console, SSH or WinBox:

    ```
    /system reset-configuration no-defaults=yes skip-backup=yes run-after-reset=bootstrap.rsc
    ```

    The device reboots and runs the script about 15 seconds after it boots.

4. **Wait for the bootstrap address.**
    - **In-band (cAPs):** `ping 10.99.0.1x` from the network answers within about a minute.
    - **OOB:** cable the laptop to the OOB port, then `ping 192.168.88.1`.

5. **Plan and apply in bootstrap mode.** The provider logs in as `admin` over plain HTTP on the bootstrap address:

    ```sh
    just tofu routeros-<device> plan -var bootstrap=true
    just tofu routeros-<device> apply -var bootstrap=true
    ```

    The plan imports the objects in the table above, plus the built-in `admin` user and, on a cAP, its radios (`wifi1`, `wifi2`). It creates everything else. It must not destroy anything.

6. **Apply again in normal mode.** The provider now logs in as the fleet user over HTTPS on the device's `routerosEndpoint`. This apply disables `admin` and the plain-HTTP `www` service:

    ```sh
    just tofu routeros-<device> apply
    just tofu routeros-<device> plan    # No changes.
    ```

7. **Check the device.**
    - **All:** `/user print` shows `admin` disabled, `/ip service print` shows `www` disabled, `www-ssl` and `api-ssl` enabled.
    - **cAP:** on rb5009, `/interface/wifi/print` lists the cAP's provisioned interfaces. On the cAP, `/interface bridge port print` lists its wifi interfaces next to `ether1`, and `/interface bridge host print` learns client MACs on them.
    - **New device:** the apply creates its `mktxp-<device>` item in `home-ops-prd`. Merge the PR that declares the device only after that apply, so mktxp's ExternalSecret resolves. Then `just tofu routeros-rb5009 apply` adds mktxp's forward rule for the device.

## Troubleshooting

|Symptom|Cause and fix|
|---|---|
|The bootstrap address does not answer after the reset|The script failed; it logged `bootstrap.rsc failed` and removed itself. Read `/log print where message~"bootstrap"` from a console, fix the cause, and restart at step 2.|
|The bootstrap plan fails with `resource not found` on an import|The script did not create that object: it failed, or the device's inputs changed after the upload. Rebuild and upload the script, and reset again.|
|The normal-mode plan cannot log in|The device's fleet user password differs from `RouterOS - user - kid`. The bootstrap apply sets it from that item: check the item, and apply again with `-var bootstrap=true`.|
|cAP clients connect, then drop with "connection lost"|The cAP's radios are not in its bridge: no wifi ports in `/interface bridge port print`. The `routeros.cap` aspect gives them the local datapath `capdp`: `just tofu routeros-<device> apply` puts it back.|
|A new device's metrics or logs are missing|mktxp and the syslog gateway's network policy list the device only after the PR that declares it is merged.|
