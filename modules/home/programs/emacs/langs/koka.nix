{
  lib,
  pkgs,
  ...
}: {
  # On macOS, GHC-built programs carry lib/links/ with symlinks to their Haskell dylibs. koka and
  # haskell-language-server both ship the same websockets and entropy libraries there, which Home
  # Manager's profile rejects as a collision. Each binary loads its libraries from its own store
  # path, not from the profile, so koka gives way on those entries. Linux builds have no lib/links.
  home.packages = [
    (
      if pkgs.stdenv.hostPlatform.isDarwin
      then lib.lowPrio pkgs.koka
      else pkgs.koka
    )
  ];
}
