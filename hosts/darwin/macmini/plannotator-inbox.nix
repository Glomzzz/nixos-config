# The Plannotator Inbox on the Mac mini, and the forwarder that publishes it on the home LAN.
#
# The Inbox always binds 127.0.0.1, so a second agent forwards port 34802 to it: what systemd's
# socket unit and socket-proxyd do on Linux. The Inbox picks a new port at every start, so socat
# forks `plannotator-inbox-connect` per connection and that reads the port each time; a restarted
# Inbox needs no restart of the forwarder.
#
# The Zero Trust route mac.route.glomzzz.com reaches the Mac's LAN address, so with WARP running,
# http://mac.route.glomzzz.com:34802 is the same window from another machine, and
# 192.168.1.4:34802 works on the home LAN and the tailnet. macOS has no per-port firewall: its
# application firewall decides by binary and silently drops connections to a Nix store binary
# nobody allowed, so the activation adds socat and the review server to that list. That is the
# equivalent of the port range the Linux firewall opens. There is no login on the Inbox: anyone
# who reaches the port reads threads and replies to agents.
{
  config,
  lib,
  pkgs,
  username,
  ...
}:
let
  inbox = config.services.plannotator-inbox;
  lanPort = toString inbox.lanPort;

  connect = pkgs.writeNuApplication {
    name = "plannotator-inbox-connect";
    runtimeInputs = [
      pkgs.plannotator
      pkgs.socat
    ];
    file = ./plannotator-inbox-connect.nu;
  };

  serve = import ../../../modules/shared/plannotator-inbox/serve.nix { inherit lib pkgs; };

  follow = pkgs.writeNuApplication {
    name = "plannotator-inbox-follow";
    runtimeInputs = [ pkgs.plannotator ];
    file = ./plannotator-inbox-follow.nu;
    substitutions."@follow@" = "${../../../modules/shared/plannotator-inbox/follow.nu}";
  };

  home = config.users.users.${username}.home;
  logDir = "${home}/Library/Logs";

  # The review servers bind 0.0.0.0 in remote mode (PLANNOTATOR_REMOTE, set for every host in
  # modules/home/programs/dev/plannotator.nix). They are Bun binaries inside the wrapper, so the
  # firewall entry names that binary.
  reviewServer = "${pkgs.plannotator}/bin/.plannotator-wrapped";
  socat = lib.getExe' pkgs.socat "socat";
in
{
  # The machine's own names (mac-mini, mac-mini.local, .ts.net) come from
  # modules/shared/plannotator-inbox.nix. The Inbox refuses every other Host (DNS rebinding), so the
  # addresses it is opened by are listed here.
  services.plannotator-inbox.extraAllowedHosts = [
    "192.168.1.4" # the Mac on the home LAN, and the address the tunnel route dials
    "100.91.84.121" # this machine's tailnet IPv4 address
    "mac.route.glomzzz.com" # the Zero Trust route name
  ];

  # The window itself. A clean stop (its Settings, or `plannotator inbox stop`) is respected:
  # KeepAlive restarts it only after a crash.
  launchd.user.agents.plannotator-inbox = {
    serviceConfig = {
      ProgramArguments = [ "${lib.getExe serve}" ];
      EnvironmentVariables = {
        # launchd's default PATH omits the Nix CLI the Inbox calls for Tailscale sharing.
        PATH = "${lib.getBin config.services.tailscale.package}/bin:/usr/bin:/bin:/usr/sbin:/sbin";
        # The agent configs belong to Home Manager, so the Inbox must not rewrite them.
        PLANNOTATOR_INBOX_CONNECT = "0";
        PLANNOTATOR_ALLOWED_HOSTS = lib.concatStringsSep "," inbox.allowedHosts;
      };
      RunAtLoad = true;
      KeepAlive.SuccessfulExit = false;
      StandardOutPath = "${logDir}/plannotator-inbox.log";
      StandardErrorPath = "${logDir}/plannotator-inbox.err.log";
    };
  };

  launchd.user.agents.plannotator-inbox-lan = {
    serviceConfig = {
      ProgramArguments = [
        socat
        "TCP-LISTEN:${lanPort},fork,reuseaddr,keepalive"
        "EXEC:${connect}/bin/plannotator-inbox-connect"
      ];
      RunAtLoad = true;
      KeepAlive = true;
      StandardOutPath = "${logDir}/plannotator-inbox-lan.log";
      StandardErrorPath = "${logDir}/plannotator-inbox-lan.err.log";
    };
  };

  # Without these entries the two listeners answer only the Mac itself, and the tunnel route
  # times out. `--add` sets the entry to "allow incoming connections"; both commands are no-ops
  # when the path is already listed, and the firewall may be off, in which case there is nothing
  # to add. A new plannotator or socat version brings a new store path, so the list keeps the old
  # entries; they name paths nothing runs any more.
  #
  # nix-darwin runs only the activation scripts it names, so this hangs off postActivation: a
  # script of its own name is dropped silently.
  #
  # A failure prints what socketfilterfw said. Measured on the Mac: socat is blocked until its
  # entry exists, while the review server already answers without one, so an entry that will not
  # add is worth seeing rather than hiding.
  system.activationScripts.postActivation.text = lib.mkAfter ''
    if /usr/libexec/ApplicationFirewall/socketfilterfw --getglobalstate 2>/dev/null | grep -q "enabled"; then
      for app in "${socat}" "${reviewServer}"; do
        if ! /usr/libexec/ApplicationFirewall/socketfilterfw --listapps 2>/dev/null | grep -qF "$app"; then
          echo "plannotator: allowing incoming connections for $app"
          add=$(/usr/libexec/ApplicationFirewall/socketfilterfw --add "$app" 2>&1) || echo "plannotator: --add failed: $add"
          unblock=$(/usr/libexec/ApplicationFirewall/socketfilterfw --unblockapp "$app" 2>&1) || echo "plannotator: --unblockapp failed: $unblock"
        fi
      done
    fi

    # A detached Inbox can survive the plist reload. Check the logged-in user's Inbox, never
    # root's, after nix-darwin has loaded the new agent. A login without a GUI has no agent.
    inbox_uid=$(id -u ${lib.escapeShellArg username})
    if launchctl print "gui/$inbox_uid/org.nixos.plannotator-inbox" >/dev/null 2>&1; then
      launchctl asuser "$inbox_uid" sudo -H -u ${lib.escapeShellArg username} -- ${follow}/bin/plannotator-inbox-follow \
        || echo "plannotator: could not verify the launchd Inbox" >&2
    fi
  '';
}
