# git and gh with kid's identity, SSH commit signing and aliases. The
# allowed signers file, from kid's registry keys, lets git verify those
# signatures locally (`git log --show-signature`).
{ config, ... }:
{
  den.aspects.apps.git = {
    homeManager =
      { lib, pkgs, ... }:
      {
        programs = {
          gh = {
            enable = true;
            settings.git_protocol = "ssh";
            settings.version = 1;
          };

          gh-dash.enable = true;

          git = {
            enable = true;
            settings = {
              difftastic.enable = true;
              user = {
                email = "arnaud.rebts@gmail.com";
                name = "Arnaud Rebts";
                signingkey = "~/.ssh/id_ed25519.pub";
              };
              fetch.prune = true;
              push = {
                default = "simple";
                followTags = true;
                autoSetupRemote = true;
              };
              pull.rebase = true;
              merge.ff = "only";
              mergetool.keepBackup = false;
              rebase.autosquash = true;
              rerere.enabled = true;
              init.defaultBranch = "main";
              gpg = {
                format = "ssh";
                ssh.allowedSignersFile =
                  config.den.users.registry.kid.sshKeys
                  |> map (key: "arnaud.rebts@gmail.com namespaces=\"git\" ${key}")
                  |> lib.concatLines
                  |> pkgs.writeText "allowed_signers"
                  |> toString;
              };
              commit.gpgsign = true;
              tag.gpgsign = true;
              alias = {
                co = "checkout";
                br = "branch";
                ci = "commit";
                cl = "clone";
                cp = "cherry-pick";
                ls = "log --decorate --oneline";
                ll = "log --decorate --numstat";
                lg = "log --decorate --graph --abbrev-commit --date=relative --all";
                st = "status -s";
                diffn = "diff --no-ext-diff";
              };
            };
          };
        };
      };
  };
}
