{ pkgs, ... }:
let
  # Firefox part of the motion-key standard (dotfiles/firefox/motion-keys, ryzome decisions 0024 and 0026):
  # privileged modules that mozilla.cfg loads at startup. A release Firefox installs only signed extensions, and an
  # extension cannot reach the vertical tab list, so they run as autoconfig code instead.
  motionKeys = pkgs.runCommand "firefox-motion-keys" { } ''
    mkdir -p $out
    cp ${../../../dotfiles/firefox/motion-keys}/*.sys.mjs $out/
    substitute ${../../../dotfiles/firefox/motion-keys/motion-keys.cfg.js} $out/motion-keys.cfg.js \
      --replace-fail @dir@ $out
  '';
in
{
  home.packages = [
    # PDFs and EPUBs go to the system default (Emacs, see
    # modules/home/programs/emacs/integration.nix) instead of Firefox's PDF.js.
    (pkgs.firefox.override {
      extraPolicies = {
        DisableBuiltinPDFViewer = true;
        Handlers.mimeTypes."application/epub+zip" = {
          action = "useSystemDefault";
          ask = false;
        };
      };
      # mozilla.cfg runs with full privileges only outside the autoconfig sandbox.
      extraAutoConfig = ''
        pref("general.config.sandbox_enabled", false);
      '';
      extraPrefsFiles = [ "${motionKeys}/motion-keys.cfg.js" ];
    })
    # Secondary browser for sites that need Chrome; Firefox remains the default.
    pkgs.google-chrome
  ];

  home.sessionVariables = {
    BROWSER = "firefox";
  };
  xdg.mimeApps.defaultApplications = {
    "text/html" = [ "firefox.desktop" ];
    "x-scheme-handler/http" = [ "firefox.desktop" ];
    "x-scheme-handler/https" = [ "firefox.desktop" ];
  };
}
