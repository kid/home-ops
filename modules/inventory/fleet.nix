# The fleet's own data: the base domain, and the supernet every network in
# modules/inventory/networks.nix carves its subnet out of.
{
  config.den.fleet = {
    domain = "home.kidibox.net";
    cidrBase = "10.0.0.0/9";
  };
}
