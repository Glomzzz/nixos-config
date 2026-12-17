{
  pkgs,
  username,
  ...
}: {
  # nushell is listed in /etc/shells by modules/shared/login-shell.nix.
  users.users.${username} = {
    isNormalUser = true;
    description = username;
    # Keep the established account identity stable for user services and files.
    uid = 1000;
    shell = pkgs.nushell;
    extraGroups = [
      "dialout"
      "networkmanager"
      "wheel"
      "render"
      "video"
    ];
  };
}
