{
  # KWallet as the Secret Service provider, also in sessions without Plasma.
  den.aspects.desktop.kwallet = {
    nixos =
      { lib, pkgs, ... }:
      {
        environment.systemPackages = with pkgs.kdePackages; [
          kwallet
          kwallet-pam
          kwalletmanager
        ];

        security.pam.services.login.kwallet = {
          enable = true;
          # mkDefault: Plasma's module sets the same package.
          package = lib.mkDefault pkgs.kdePackages.kwallet-pam;
        };
      };
  };
}
