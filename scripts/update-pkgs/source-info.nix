# The URL and pinned hash of a package's source on one platform, as JSON. run.nu uses it to refresh
# the hashes of platforms other than the one nix-update ran on (other-systems). UPDATE_REPO,
# UPDATE_PKG and UPDATE_SYSTEM name the repository, package and platform, as in default.nix.
{
  repo ? builtins.getEnv "UPDATE_REPO",
  pkg ? builtins.getEnv "UPDATE_PKG",
}: let
  pkgs = import ./default.nix {inherit repo;};
  src = pkgs.${pkg}.src;
in
  builtins.toJSON {
    url = builtins.head src.urls;
    hash = src.outputHash;
  }
