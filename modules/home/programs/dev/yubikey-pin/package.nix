{
  pkgs,
  cardSerial,
  nushell ? pkgs.nushell,
}: let
  nuApplication = import ../../../shell/nu-application.nix {inherit pkgs nushell;};
in
  nuApplication {
    name = "pinentry-yubikey-sops";
    text = ''
      def --wrapped main [...args: string] {
          ^${pkgs.python3}/bin/python3 ${./pinentry.py} --fallback ${pkgs.pinentry-qt}/bin/pinentry --card-serial ${builtins.toJSON cardSerial} ...$args
      }
    '';
    meta.mainProgram = "pinentry-yubikey-sops";
  }
