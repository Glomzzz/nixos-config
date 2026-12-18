{
  pkgs,
  cardSerial,
}:
{
  # Socket-activated: the service starts on the first pinentry request and holds the saved PIN
  # (plans/pinentry-service-design.md, section 9). pinentry talks to it over the socket below.
  systemd.user.sockets.yubikey-pin-relay = {
    Unit.Description = "Saved card PIN relay socket";
    Socket = {
      ListenStream = "%t/yubikey-pin/relay.sock";
      DirectoryMode = "0700";
      SocketMode = "0600";
    };
    Install.WantedBy = [ "sockets.target" ];
  };

  systemd.user.services.yubikey-pin-relay = {
    Unit = {
      Description = "Saved card PIN relay";
      Requires = [ "yubikey-pin-relay.socket" ];
      After = [ "yubikey-pin-relay.socket" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.yubikey-pin-relay}/bin/yubikey-pin-relay serve --card-serial ${cardSerial}";
      Restart = "on-failure";
    };
  };
}
