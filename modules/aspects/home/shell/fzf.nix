# fzf, its zsh key bindings and fzf-tab. The file widget is on Ctrl-F: shell.atuin
# takes Ctrl-T.
_: {
  den.aspects.home.shell.fzf.homeManager =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      fd = "${lib.getExe pkgs.fd} --hidden --follow --exclude .git";
    in
    {
      programs.fzf = {
        enable = true;
        defaultCommand = "${fd} --type f";
        fileWidget.command = fd;
        changeDirWidget.command = "${fd} --type d";
        # home-manager warns when fzf and Atuin both bind it.
        historyWidget.command = lib.mkIf config.programs.atuin.enable "";
      };

      programs.zsh = {
        # After zsh-vi-mode (shell.zsh), whose keymap setup would otherwise
        # replace fzf-tab's Tab binding.
        plugins = lib.mkAfter [
          {
            name = "fzf-tab";
            src = "${pkgs.zsh-fzf-tab}/share/fzf-tab";
          }
        ];
        # After fzf's key-bindings.zsh, which defines the widget.
        initContent = lib.mkAfter ''
          if [[ $options[zle] = on ]]; then
            bindkey -M emacs '^F' fzf-file-widget
            bindkey -M viins '^F' fzf-file-widget
            bindkey -M vicmd '^F' fzf-file-widget
          fi
        '';
      };
    };
}
