# Plannotator answers a Host only when it was told about that name or address. The shared module
# (modules/shared/plannotator-inbox.nix) supplies the machine's hostname (nixos) and the tailnet
# domain; opened by MagicDNS short name or by address, the browser sends "zephyrus" or the tailnet
# IPv4 address as Host, so the laptop states both here.
_: {
  services.plannotator-inbox.extraAllowedHosts = [
    "zephyrus"
    "100.116.23.53"
  ];
}
