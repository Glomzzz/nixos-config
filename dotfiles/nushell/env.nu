# Environment for nushell. Home Manager loads the session variables (home.sessionVariables,
# home.sessionPath) before this file. Edits here take effect after a rebuild.

# Home Manager's session-vars guard (__HM_SESS_VARS_SOURCED) is set by the hm-session-vars.nu loaded
# above. Hide it so the login shell does not pass it to niri-session, which imports its environment
# into the systemd user manager. An inherited guard makes every later nushell skip the PATH update
# until the next login.
hide-env --ignore-errors __HM_SESS_VARS_SOURCED
