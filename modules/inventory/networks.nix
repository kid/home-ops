# The fleet's VLANs.
let
  tld = "home.kidibox.net";

  dnsUpstreamServers = [
    "9.9.9.9"
    "149.112.112.112"
  ];
  ntpUpstreamServers = [
    "162.159.200.1"
    "162.159.200.123"
  ];
in
{
  den.networks = {
    Management = {
      vlanId = 99;
      prefix = 16;
      domain = "mgmt.${tld}";
      interfaceLists = [ "MANAGEMENT" ];
      internetAccess = true;
    };

    Servers = {
      vlanId = 10;
      domain = "srv.${tld}";
      internetAccess = true;
    };

    # VLAN 42 stays unused: its /24 is prd's LoadBalancer pool.

    IotLocal = {
      vlanId = 50;
      domain = "iot-local.${tld}";
      internetAccess = false;
    };

    # Router DNS: coreelec resolves plex.kidibox.net through the router's external-dns records.
    IotInternet = {
      vlanId = 51;
      domain = "iot-internet.${tld}";
      dhcpNtpServers = ntpUpstreamServers;
      internetAccess = true;
    };

    Trusted = {
      vlanId = 100;
      domain = "lan.${tld}";
      internetAccess = true;
    };

    Guest = {
      vlanId = 101;
      domain = "iot.${tld}";
      dhcpDnsServers = dnsUpstreamServers;
      dhcpNtpServers = ntpUpstreamServers;
      internetAccess = true;
    };
  };
}
