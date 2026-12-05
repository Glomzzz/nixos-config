{...}: {
  # The Inbox writes its own unit file (plannotator-inbox.service, with the data directory and login item),
  # and rewrites it when it runs. Home Manager therefore does not define the unit. It adds only a drop-in,
  # which systemd reads on top of that file and which survives the rewrites. CONNECT=0 keeps the Inbox from
  # connecting agents by editing their configs, which Home Manager owns. A plain `plannotator inbox` run would
  # do that.
  xdg.configFile."systemd/user/plannotator-inbox.service.d/connect.conf".text = ''
    [Service]
    Environment=PLANNOTATOR_INBOX_CONNECT=0
  '';
}
