# kid user registry entry (den.users.registry fleet pattern — see
# modules/den/schema/users.nix, modules/den/policies/users.nix), and kid's
# user aspect: home-manager with the CLI baseline on every host, plus the
# host's own homeManager content through host-aspects.
{ den, ... }:
{
  den.users.registry.kid = {
    groups = [ "admins" ]; # den.accessGroups, matched against login gates (modules/den/policies/users.nix)
    classes = [ "homeManager" ];
    sshKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAcnmLrPeTJeKsasfU0qn4sP4lBNeOUgRG4iZDS8nyEo kid@vulkan"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHIM3nsk3HxvEcplSqwynh9V2NzlYdI10mrR746SiJZb kid@fw13"
    ];
    # Post-quantum age recipients for the repo's sops files, one per machine
    # (`age-keygen -pq -o ~/.config/sops/age/keys.txt`).
    ageRecipients = [
      # fw13
      "age1pq1nwdjhpnsppmxsf9ahnym6gmx39wzuhe34x35pwcr9x4wz7n57gfjnd9tnlvvcndru457q7pe6gphj5aenmcxynrskzx3f6zamt2flx3854n909emtjntc23qgd9zv3duf4nfch5s49nctdr3gcssz2h5wl8ufjulz56ldjykrdrmjtdnyrfa3xefj45v6j70jefgggxktsnr8ywrwm9law9cpupvdewqvwf6rqy86azgnqxv73x9rva6992enwdl6f676sdu4pen0px9wwgs59nzajewpsqfmhtrdmp49ylpcw0lmzjthv5yy4fyp5gtspwq8j0ztdd0sj5vlpgmdvcq42ea4xkxkwzjr7p2e3unvgpjngcpghqkrfqz5c2vwdtjak0enqt9weu57fkxlwz3yk32x766ppehg68mjf47vyrc9jgu2evc0e2d20vcsuxgkpqsnvrgprcy03xh89dxhdgutxphfynsetdsw823ngrtlyshhqakcqjcx3wucsmdfph725jmfp3lf03r98uzcztfjwdvmw9y3xc89ddjhm36henvwuq5s59p2jj6kz4jzf3mtngcpg0xxy6jve53yypjcjj8wzelc8yn0sgf2p9v362ja8j5cwql4x7vw69hnfjlf2xgkars222t0z0ynv9a7etmxaarsqjsrrnc4p9qd2p83zqgf92vzm9hqvspnjgd2hp2t22ac6kpfq6nxdahpj4pdzgm49dfe09f8fx6p8lz5zddvu93cedqdmtu59krhjcqst760s42yvykclcfwdqtqr0t57jnf3r76xw9jezvdzq2dnt7e0r4jlxxfvrjcuqp75dszvdrtqse7c0vjp5g2es498dq836edvngnzvjuucwfw72hqm5xxldpne5p3zzv9d62srzfcfsel3uj8pwkp0mc2a5rzeh9wws53vvce6kdqeewlpydptvxtwtzy0wp9arpvyj66588wqnvgq930kap8j77w4h6eue2cf2cjcqee0qtwtt2wcdy9uddkpjl89kczjtcs0sr285jjttkgz64epyte8742at6qux4jtuumy3e33zzetl00k5uu5el7j4p5t4r7dx0rf3klmx723rwk6cv42k3fc3dsrkr3c6jpvuhjpl4hqvgzukkq679y7l9guuvunrm5m57vzn5dj5qse573e39jzjkcyreadrf9hp3qnnzqg8a7get7emxym59t260nhtvvmrr664lw3gcx76e9765t55s0yqmly66z65x5nhfp86jdgx5srzqdsxlujgp8hztgklzj6hkv4ve4tka2azlc8mskq0pzlygst7nkj26q7fqssyfymef0vdus6qpjq62ktxs5f5wthw20wuzzawyqdg466kkhp4f656tjmhwae3cdsxst5h08kpgjevhjetx4dce4nflsevx6e3pe2vqjushwc659jynf6u8y63pt6w2m8e52xcjupd704v7xfzhsh8zyycjdna2gr7m43v6qw5c9230za3v2g88t9dajy3er8s2june35ds46sv29nf7z9u5kjwekvddt8jjxrw7f499grfxgewyphcqhva238fppy0lt50sv2dgy6wdpevafuu95g2cnqqkhnz988vgzvzsc7xwxyzdsvsly8srz7vwf2q3lu9dsfertnvfnvx5gd5mgwezpnfeg2fkxxkcxmshxfx27wwe4glkg7ty2u68r4j9z0w9mprzpt53cefvqv3ytyg4yu2kye7jzm87jwrgtny3tkzyj3rxjz7akuesgqpqjtmk6sr77a4wx369ajndw00a6jga83yt2dknh72yhqhenp9dn3sqsnamzdfdkmuf4nwd7wx7275sdf6jh2sx933s2aecmgzxulgsg4z2t0l6svvdxhchrhx60ww0z0dh5lyxkte5l03tt90s2k25dp"
    ];
    hashedPassword = "$y$j9T$aTrKe3LPuhd9zCvCSs4KP1$/V7Blv9MLvM5JWQYjLQrTcc2TzrDpcjHdDdqlSP0Aq2";
    displayName = "Arnaud Rebts";
    mail = [ "arnaud.rebts@gmail.com" ];
  };

  den.aspects.kid = {
    includes = [
      den.batteries.host-aspects
      den.aspects.users.privileged
      den.aspects.users.hm-defaults
      den.aspects.profiles.cli
    ];

    homeManager =
      { osConfig, lib, ... }:
      {
        home.stateVersion = osConfig.system.stateVersion;
        systemd.user.startServices = lib.mkDefault "sd-switch";
      };
  };
}
