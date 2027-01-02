# Kid's Rex server image: rex plus the repo's tooling and a single-user Nix owning /nix.
{
  dockerTools,
  writeTextDir,
  rex,
  nix,
  git,
  gh,
  bashInteractive,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  gawk,
  diffutils,
  gnutar,
  gzip,
  less,
  ncurses,
  jq,
  yq,
  just,
  kubectl,
  fluxcd,
  kubernetes-helm,
  opentofu,
  sops,
  age,
  secretspec,
}:
let
  uid = 12022;
  gid = 12022;
  caBundle = "/etc/ssl/certs/ca-bundle.crt";
in
dockerTools.streamLayeredImage {
  name = "home-ops/rex";
  inherit uid gid;
  uname = "rex";
  gname = "rex";
  includeNixDB = true;
  contents = [
    rex
    nix
    git
    gh
    bashInteractive
    coreutils
    findutils
    gnugrep
    gnused
    gawk
    diffutils
    gnutar
    gzip
    less
    ncurses
    jq
    yq
    just
    kubectl
    fluxcd
    kubernetes-helm
    opentofu
    sops
    age
    secretspec
    dockerTools.binSh
    dockerTools.usrBinEnv
    dockerTools.caCertificates
    (dockerTools.fakeNss.override {
      extraPasswdLines = [ "rex:x:${toString uid}:${toString gid}:rex:/home/rex:/bin/bash" ];
      extraGroupLines = [ "rex:x:${toString gid}:" ];
    })
    (writeTextDir "etc/nix/nix.conf" ''
      experimental-features = nix-command flakes pipe-operators
      build-users-group =
      sandbox = false
    '')
    (writeTextDir "etc/gitconfig" ''
      [user]
        name = kid-agent
        email = kid-agent@users.noreply.github.com
      [credential "https://github.com"]
        helper = !gh auth git-credential
      [init]
        defaultBranch = main
      [push]
        autoSetupRemote = true
    '')
  ];
  # Otherwise root-owned.
  fakeRootCommands = ''
    mkdir -p nix/store nix/var/nix/gcroots nix/var/nix/profiles
    chown -R ${toString uid}:${toString gid} nix
  '';
  config = {
    User = "${toString uid}:${toString gid}";
    WorkingDir = "/home/rex";
    Entrypoint = [
      "/bin/rex"
      "server"
      "run"
      "--state-dir"
      "/home/rex/.local/state/rex"
      "--extra-listen"
      "0.0.0.0:7297"
      "--allow-anonymous"
      "--log-format"
      "json"
    ];
    Env = [
      "PATH=/bin"
      "HOME=/home/rex"
      "USER=rex"
      "SHELL=/bin/bash"
      "NIX_PAGER=cat"
      "REX_RUNTIME_DIR=/run/rex"
      "XDG_RUNTIME_DIR=/run/rex"
      "SSL_CERT_FILE=${caBundle}"
      "NIX_SSL_CERT_FILE=${caBundle}"
      "GIT_SSL_CAINFO=${caBundle}"
      "TERMINFO_DIRS=${rex}/share/terminfo:${ncurses}/share/terminfo"
    ];
    Labels."org.opencontainers.image.source" = "https://github.com/kid/home-ops";
  };
}
