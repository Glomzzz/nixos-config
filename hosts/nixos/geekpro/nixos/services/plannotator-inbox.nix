# Plannotator answers a Host only when it was told about that name or address. The shared module
# (modules/shared/plannotator-inbox.nix) supplies the machine's hostname (geekpro) and the tailnet
# domain; opened by address, the browser sends the tailnet IPv4 address as Host, so this desktop
# states its own here.
_: {
  services.plannotator-inbox.extraAllowedHosts = [ "100.121.203.5" ];
}
