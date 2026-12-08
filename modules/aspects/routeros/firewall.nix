# A RouterOS device's firewall: its routerosInputs.firewall plus the `firewall` quirk.
# Rules are keyed "<chain>-<hash of the rule>": adding or removing one leaves the others
# alone, and routeros_move_items puts them in order.
{ lib, ... }:
let
  vlanRuleFields = [
    "comment"
    "action"
    "disabled"
    "protocol"
    "out_interface"
    "out_interface_list"
    "src_address"
    "src_address_list"
    "src_port"
    "dst_address"
    "dst_address_list"
    "dst_port"
  ];
  inputRuleFields = [
    "comment"
    "action"
    "disabled"
    "protocol"
    "in_interface"
    "in_interface_list"
    "src_address"
    "dst_address"
    "dst_port"
  ];

  # Ports are strings in RouterOS's API.
  normalize =
    fields: rule:
    (
      lib.getAttrs (lib.intersectLists fields (lib.attrNames rule)) rule
      |> lib.mapAttrs (
        name: value:
        if
          lib.elem name [
            "dst_port"
            "src_port"
          ]
        then
          toString value
        else
          value
      )
    )
    // {
      fromInputs = true;
    };

  filterFields = [
    "connection_state"
    "in_interface"
    "out_interface"
    "in_interface_list"
    "out_interface_list"
    "protocol"
    "dst_port"
    "src_port"
    "src_address"
    "dst_address"
    "src_address_list"
    "dst_address_list"
    "jump_target"
  ];

  noForwardIpv4 = [
    {
      comment = "RFC6890";
      address = "0.0.0.0/8";
    }
    {
      comment = "RFC6890";
      address = "169.254.0.0/16";
    }
    {
      comment = "RFC6890: reserved";
      address = "240.0.0.0/4";
    }
    {
      comment = "RFC6890: limited broadcast";
      address = "255.255.255.255";
    }
  ];
  addrListName = address: "firewall_no_forward_${lib.replaceStrings [ "." "/" ] [ "_" "_" ] address}";
in
{
  den.aspects.routeros.firewall = {
    tofu =
      {
        routerosDevice,
        firewall ? [ ],
        ...
      }:
      let
        stack = routerosDevice.aspect.routerosInputs.firewall;
        inherit (stack) inputs;

        byNetwork = lib.groupBy (f: f.network) firewall;

        # Clusters sharing a network emit identical rules.
        mergeDir =
          dir: manual:
          let
            names = lib.unique (builtins.attrNames manual ++ builtins.attrNames byNetwork);
          in
          lib.genAttrs names (
            name:
            lib.unique (lib.concatMap (f: f.${dir} or [ ]) (byNetwork.${name} or [ ]))
            ++ (manual.${name} or [ ])
          )
          |> lib.filterAttrs (_: rules: rules != [ ]);

        vlansInputRules = mergeDir "input" inputs.vlans_input_rules;
        vlansForwardRules = mergeDir "forward" inputs.vlans_forward_rules;
        vlans = lib.attrValues inputs.vlans;

        inputRules = [
          {
            action = "accept";
            connection_state = "established,related,untracked";
          }
          {
            comment = "Allow everything on management interfaces";
            action = "accept";
            in_interface_list = inputs.mgmt_interface_list;
          }
        ]
        ++ map (vlan: {
          action = "jump";
          jump_target = "input-${vlan.name}";
          in_interface = vlan.name;
        }) vlans
        ++ map (normalize inputRuleFields) (inputs.input_rules or [ ]);

        forwardRules = [
          {
            action = "fasttrack-connection";
            connection_state = "established,related";
          }
          {
            action = "accept";
            connection_state = "established,related";
          }
          {
            action = "drop";
            connection_state = "invalid";
          }
          {
            comment = "Allow everything on management interfaces";
            action = "accept";
            in_interface_list = inputs.mgmt_interface_list;
          }
        ]
        ++ map (vlan: {
          action = "jump";
          jump_target = "forward-${vlan.name}";
          in_interface = vlan.name;
        }) vlans
        ++ [
          {
            comment = "Drop bad forward IPs";
            action = "drop";
            src_address_list = "no_forward_ipv4";
          }
        ];

        # The DNS rules' `port` is ignored: they match any port.
        vlanRules =
          vlan:
          let
            input = "input-${vlan.name}";
          in
          map (r: r // { chain = input; }) [
            {
              comment = "Allow ICMP from ${vlan.name}";
              action = "accept";
              protocol = "icmp";
              dst_address = vlan.address;
            }
            {
              comment = "Allow DNS over TCP from ${vlan.name}";
              action = "accept";
              protocol = "tcp";
              dst_address = vlan.address;
            }
            {
              comment = "Allow DNS over UDP from ${vlan.name}";
              action = "accept";
              protocol = "udp";
              dst_address = vlan.address;
            }
            {
              comment = "Allow DHCP on ${vlan.name}";
              action = "accept";
              protocol = "udp";
              dst_port = "67";
              dst_address = vlan.address;
            }
            {
              comment = "Allow NTP on ${vlan.name}";
              action = "accept";
              protocol = "udp";
              dst_port = "123";
              dst_address = vlan.address;
            }
          ]
          ++ map (r: normalize vlanRuleFields r // { chain = input; }) (vlansInputRules.${vlan.name} or [ ])
          ++ map (r: normalize vlanRuleFields r // { chain = "forward-${vlan.name}"; }) (
            vlansForwardRules.${vlan.name} or [ ]
          );

        rules =
          map (r: r // { chain = "input"; }) inputRules
          ++ map (r: r // { chain = "forward"; }) forwardRules
          ++ lib.concatMap vlanRules vlans;

        # Within a chain, rules keep their order; chains in name order, as before.
        ordered =
          rules
          |> lib.groupBy (r: r.chain)
          |> lib.mapAttrsToList (
            chain: chainRules:
            lib.imap0 (i: rule: {
              inherit rule;
              key = "${chain}-${
                removeAttrs rule [ "fromInputs" ]
                |> builtins.toJSON
                |> builtins.hashString "sha256"
                |> lib.substring 0 8
              }";
              # The key a rule had when keys were positions.
              positionKey = "${chain}-${lib.fixedWidthNumber 3 i}";
            }) chainRules
          )
          |> lib.concatLists;

        keyed =
          let
            duplicates =
              ordered
              |> map (r: r.key)
              |> lib.groupBy lib.id
              |> lib.filterAttrs (_: ks: lib.length ks > 1);
          in
          if duplicates != { } then
            throw "RouterOS device ${routerosDevice.name}: identical firewall rules ${lib.concatStringsSep ", " (lib.attrNames duplicates)}"
          else
            ordered |> map (r: lib.nameValuePair r.key r.rule) |> lib.listToAttrs;

        ruleName = key: "firewall_${key}";
        ruleRef = key: "routeros_ip_firewall_filter.${ruleName key}";
      in
      {
        # From the position keys; can go once every device's stack is applied.
        moved = map (r: {
          from = ruleRef r.positionKey;
          to = ruleRef r.key;
        }) ordered;

        resource.routeros_ip_firewall_addr_list = lib.listToAttrs (
          map (
            entry:
            lib.nameValuePair (addrListName entry.address) {
              list = "no_forward_ipv4";
              inherit (entry) address comment;
            }
          ) noForwardIpv4
        );

        resource.routeros_ip_firewall_filter =
          lib.mapAttrs' (
            key: rule:
            lib.nameValuePair (ruleName key) (
              lib.getAttrs (lib.intersectLists filterFields (lib.attrNames rule)) rule
              // {
                inherit (rule) chain action;
                comment = lib.concatStringsSep ": " (
                  [ "Managed by Terraform" ] ++ lib.optional (rule ? comment) rule.comment
                );
                # null unless set for input rules, false for the device's own.
              }
              // lib.optionalAttrs (rule ? disabled || !(rule.fromInputs or false)) {
                disabled = rule.disabled or false;
              }
              // {
                log = false;
                depends_on = map (e: "routeros_ip_firewall_addr_list.${addrListName e.address}") noForwardIpv4;
                lifecycle.create_before_destroy = true;
              }
            )
          ) keyed
          # Last, so the connection survives the initial apply.
          // {
            firewall_drop_forward = {
              chain = "forward";
              action = "drop";
              depends_on = map ruleRef (lib.attrNames keyed);
            };
            firewall_drop_input = {
              chain = "input";
              action = "drop";
              depends_on = map ruleRef (lib.attrNames keyed);
            };
          };

        resource.routeros_move_items.firewall = {
          resource_path = "/ip/firewall/filter";
          sequence = map (r: "\${${ruleRef r.key}.id}") ordered ++ [
            "\${routeros_ip_firewall_filter.firewall_drop_forward.id}"
            "\${routeros_ip_firewall_filter.firewall_drop_input.id}"
          ];
        };

        resource.routeros_ip_firewall_nat.firewall_wan = {
          comment = "WAN Masquerade";
          chain = "srcnat";
          action = "masquerade";
          out_interface_list = inputs.wan_interface_list;
        };
      };
  };
}
