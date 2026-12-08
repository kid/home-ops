# IPv4 CIDR arithmetic: Terraform's cidrsubnet()/cidrhost(), which nixpkgs lacks.
{ lib, ... }:
let
  pow2 = n: if n == 0 then 1 else 2 * pow2 (n - 1);

  ipToInt =
    ip:
    let
      parts = ip |> lib.splitString "." |> map lib.toInt;
    in
    (builtins.elemAt parts 0) * 16777216
    + (builtins.elemAt parts 1) * 65536
    + (builtins.elemAt parts 2) * 256
    + (builtins.elemAt parts 3);

  intToIp =
    i:
    let
      o1 = i / 16777216;
      r1 = i - o1 * 16777216;
      o2 = r1 / 65536;
      r2 = r1 - o2 * 65536;
      o3 = r2 / 256;
      o4 = r2 - o3 * 256;
    in
    "${toString o1}.${toString o2}.${toString o3}.${toString o4}";

  parseCidr =
    cidr:
    let
      parts = lib.splitString "/" cidr;
    in
    {
      base = builtins.elemAt parts 0 |> ipToInt;
      prefixLength = builtins.elemAt parts 1 |> lib.toInt;
    };

  cidrsubnet =
    prefix: newbits: netnum:
    let
      p = parseCidr prefix;
      newPrefixLength = p.prefixLength + newbits;
      subnetBase = p.base + netnum * pow2 (32 - newPrefixLength);
    in
    "${intToIp subnetBase}/${toString newPrefixLength}";

  # A negative hostnum counts back from the end of the range.
  cidrhost =
    prefix: hostnum:
    let
      p = parseCidr prefix;
      hostBits = 32 - p.prefixLength;
      effectiveHostnum = if hostnum < 0 then pow2 hostBits + hostnum else hostnum;
    in
    intToIp (p.base + effectiveHostnum);

  prefixLength = cidr: (parseCidr cidr).prefixLength;
in
{
  _module.args.cidrLib = {
    inherit
      ipToInt
      cidrsubnet
      cidrhost
      prefixLength
      ;
  };
}
