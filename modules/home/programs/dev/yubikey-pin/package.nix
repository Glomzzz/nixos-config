{
  pkgs,
  nushell ? pkgs.nushell,
}: let
  nuApplication = import ../../../shell/nu-application.nix {inherit pkgs nushell;};
in
  nuApplication {
    name = "pinentry-yubikey-sops";
    text = ''
      def --wrapped main [...args: string] {
          ^${pkgs.yubikey-pin-relay}/bin/yubikey-pin-relay pinentry --fallback ${pkgs.pinentry-qt}/bin/pinentry ...$args
      }
    '';
    meta.mainProgram = "pinentry-yubikey-sops";
  }
