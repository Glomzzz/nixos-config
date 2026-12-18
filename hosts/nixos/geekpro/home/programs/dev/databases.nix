# PostgreSQL 16 for the shell-rsi-code workflow on the GeekPro desktop only. Node.js and the
# other shell-rsi-code tools come from the shared Home Manager configuration.
{ pkgs, ... }: {
  home.packages = [ pkgs.postgresql_16 ];
}
