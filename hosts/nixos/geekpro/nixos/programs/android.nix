# Android Studio on the GeekPro desktop. Its SDK Manager installs the SDK, emulator,
# NDK, and system images under ~/Android/Sdk. Shared Android tooling (adb, KVM access,
# emulator environment) stays in modules/nixos/programs/android.nix.
{ pkgs, ... }: {
  environment.systemPackages = [ pkgs.android-studio ];
}
