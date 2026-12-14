# The Inbox answers a Host only when it was told about that name or address. The shared module
# (modules/services/home/plannotator-inbox.nix) supplies the machine's own names and the tailnet
# domain; opened by address, the browser sends the tailnet IPv4 address as Host, so the laptop
# states its own here.
{...}: {
  plannotator.inbox.extraAllowedHosts = ["100.116.23.53"];
}
