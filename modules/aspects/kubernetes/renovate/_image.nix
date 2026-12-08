# Renovate's executor image: renovate plus a single-user Nix owning /nix, so
# postUpgradeTasks can `nix run` (the operator rejects hostPath).
{
  callPackage,
  dockerTools,
  writeTextDir,
  renovate,
  nix,
  git,
  coreutils,
  gnugrep,
  gnused,
  findutils,
  gnutar,
  gzip,
}:
let
  uid = 12021;
  gid = 12021;
in
dockerTools.streamLayeredImage {
  name = "home-ops-renovate";
  inherit uid gid;
  uname = "renovate";
  gname = "renovate";
  includeNixDB = true;
  contents = [
    renovate
    nix
    git
    coreutils
    gnugrep
    gnused
    findutils
    gnutar
    gzip
    (callPackage ./_refresh-nix-hash.nix { })
    dockerTools.binSh
    dockerTools.usrBinEnv
    dockerTools.caCertificates
    (dockerTools.fakeNss.override {
      extraPasswdLines = [ "renovate:x:${toString uid}:${toString gid}:renovate:/tmp:/bin/sh" ];
      extraGroupLines = [ "renovate:x:${toString gid}:" ];
    })
    (writeTextDir "etc/nix/nix.conf" ''
      experimental-features = nix-command flakes pipe-operators
      build-users-group =
      sandbox = false
    '')
  ];
  # Otherwise root-owned.
  fakeRootCommands = ''
    mkdir -p nix/store nix/var/nix/gcroots nix/var/nix/profiles
    chown -R ${toString uid}:${toString gid} nix
  '';
  config = {
    User = "${toString uid}:${toString gid}";
    WorkingDir = "/tmp";
    Env = [
      "PATH=/bin"
      "HOME=/tmp"
      "USER=renovate"
      "NIX_PAGER=cat"
      "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
    ];
    Labels."org.opencontainers.image.source" = "https://github.com/kid/home-ops";
  };
}
