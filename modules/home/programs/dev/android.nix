{
  config,
  lib,
  pkgs,
  ...
}: let
  nuApplication = import ../../shell/nu-application.nix {
    inherit pkgs;
    nushell = pkgs.nushell;
  };
  androidEmulatorFeatures = nuApplication {
    name = "android-emulator-features";
    runtimeInputs = [pkgs.coreutils pkgs.findutils];
    file = ./android-emulator-features.nu;
    substitutions = {
      "@libpng@" = "${pkgs.libpng.out}/lib/libpng16.so.16";
      "@libxkbfile@" = "${pkgs.libxkbfile.out}/lib/libxkbfile.so.1";
      "@libbsd@" = "${pkgs.libbsd.out}/lib/libbsd.so.0";
    };
  };
in {
  home.sessionVariables = {
    # Android Studio is storing AVDs under XDG config on this host. Export the
    # paths so direct emulator CLI invocations resolve the same AVD location.
    ANDROID_EMULATOR_HOME = "${config.xdg.configHome}/.android";
    ANDROID_AVD_HOME = "${config.xdg.configHome}/.android/avd";
  };

  home.activation.androidEmulatorFeatures = lib.hm.dag.entryAfter ["writeBoundary"] ''
    run ${androidEmulatorFeatures}/bin/android-emulator-features
  '';
}
