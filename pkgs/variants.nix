# Packages that one by-name file builds with arguments, which the argument-free callPackage in default.nix cannot do.
{
  # By-name directories that are not an attribute under their own name, or are built here with arguments.
  bases = [
    "ffmpeg91"
    "graalvm-oracle"
  ];

  make = final: prev: {
    # Built on the ffmpeg of the layer below, as it has been since it was registered by hand.
    ffmpeg91 = final.callPackage ./by-name/ffmpeg91/package.nix { ffmpeg = prev.ffmpeg; };
    # One file, two JDK releases.
    graalvm-oracle-21 = final.callPackage ./by-name/graalvm-oracle/package.nix { jdk = "21"; };
    graalvm-oracle-25 = final.callPackage ./by-name/graalvm-oracle/package.nix { jdk = "25"; };
  };
}
