{
  pkgs,
  username,
  ...
}: {
  # The login shell must be listed in /etc/shells for login programs that check it.
  environment.shells = [pkgs.nushell];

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
