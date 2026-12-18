# Oracle GraalVM 21 and 25 on the Mac mini (pkgs/by-name/graalvm-oracle/package.nix). They stay off PATH: GraalVM and
# the JDK that jdt-language-server runs on all ship bin/java, and macOS refuses to build one profile
# with two equal-priority packages that ship the same file. Each JDK is linked under
# ~/.local/share/graalvm/<jdk> and named by GRAALVM_<jdk>_HOME instead, so
# $GRAALVM_21_HOME/bin/java and $GRAALVM_25_HOME/bin/native-image are the entry points.
{
  pkgs,
  username,
  ...
}:
{
  environment.variables = {
    GRAALVM_21_HOME = "${pkgs.graalvm-oracle-21}";
    GRAALVM_25_HOME = "${pkgs.graalvm-oracle-25}";
  };

  home-manager.users.${username}.xdg.dataFile = {
    "graalvm/21".source = pkgs.graalvm-oracle-21;
    "graalvm/25".source = pkgs.graalvm-oracle-25;
  };
}
