# Oracle GraalVM for the Mac mini (aarch64-darwin). nixpkgs ships GraalVM 17 and 25 only, and its
# buildGraalvm derivation unpacks into $out with a Linux-only header fixup and a native-image install
# check, so this unpacks the official macOS tarball as it is: a JDK with no build step. Versions and
# hashes are the ones Oracle publishes next to each tarball (<url>.sha256); update them by hand,
# update-pkgs reports this package as not automated because it has no GitHub source.
{
  lib,
  stdenvNoCC,
  fetchurl,
  jdk,
}: let
  releases = {
    "21" = {
      version = "21.0.12";
      hash = "sha256-qYlIw6GtA3/i3eXICwayFKX4DBINj8JFPRVVCM9ne+s=";
    };
    "25" = {
      version = "25.0.4";
      hash = "sha256-C3niPBM/rLrS96pVo7dtF71Z0voV4nNbtjORrOIj/RM=";
    };
  };
  release = releases.${jdk} or (throw "graalvm-oracle: no release for JDK ${jdk}");
in
  stdenvNoCC.mkDerivation {
    pname = "graalvm-oracle-${jdk}";
    version = release.version;

    src = fetchurl {
      url = "https://download.oracle.com/graalvm/${jdk}/archive/graalvm-jdk-${release.version}_macos-aarch64_bin.tar.gz";
      hash = release.hash;
    };

    strictDeps = true;
    dontConfigure = true;
    dontBuild = true;
    # The Mach-O binaries carry code signatures; stripping breaks them.
    dontStrip = true;

    # The tarball is graalvm-jdk-<version>+<build>/Contents/Home/..., as nixpkgs' graalvm unpackPhase
    # assumes for Darwin. Only the JDK home is copied, not the Contents wrapper around it.
    # genericBuild leaves the working directory inside the unpacked source root and keeps sourceRoot as
    # the bare directory name, so the JDK home is looked up both ways and the build stops when neither
    # exists instead of failing later with a bare cp error.
    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      jdkHome="Contents/Home"
      if [ ! -d "$jdkHome" ]; then
        jdkHome="$sourceRoot/Contents/Home"
      fi
      if [ ! -d "$jdkHome" ]; then
        echo "graalvm-oracle: no Contents/Home under $PWD" >&2
        exit 1
      fi
      cp -a "$jdkHome/." "$out/"
      if [ ! -x "$out/bin/java" ]; then
        echo "graalvm-oracle: no bin/java in $out after unpacking" >&2
        exit 1
      fi
      runHook postInstall
    '';

    meta = {
      description = "Oracle GraalVM ${jdk}";
      homepage = "https://www.graalvm.org/";
      license = lib.licenses.unfree;
      platforms = ["aarch64-darwin"];
      sourceProvenance = with lib.sourceTypes; [binaryNativeCode];
    };
  }
