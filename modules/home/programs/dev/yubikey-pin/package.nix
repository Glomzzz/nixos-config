{ pkgs }:
pkgs.writeNuApplication {
  name = "pinentry-yubikey-sops";
  text = ''
    def --wrapped main [...args: string] {
        ^${pkgs.yubikey-pin-relay}/bin/yubikey-pin-relay pinentry --fallback ${pkgs.pinentry-qt}/bin/pinentry ...$args
    }
  '';
  meta.mainProgram = "pinentry-yubikey-sops";
}
