# nushell is the login shell. It must be listed in /etc/shells for login programs that check it, and on the
# Mac for chsh to accept it (the Mac's login shell is set by hand, docs/macmini.md).
{ pkgs, ... }: {
  environment.shells = [ pkgs.nushell ];
}
