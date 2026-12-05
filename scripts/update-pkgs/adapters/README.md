# Adapters

An adapter reads a version source that nix-update cannot read, such as a web
page or a vendor manifest. Two directories are searched on every `check`:

- `scripts/update-pkgs/adapters/` in nixos-config, for packages declared there;
- `update-pkgs/adapters/` in the target repository (`-C REPO`), for packages
  declared there. Each repository owns the adapters for its own sources, so
  nixos-config carries no adapter for another repository's packages.

Adapters are nushell scripts (`*.nu`); a target repository may also use `*.sh`. Every adapter is called as `<adapter> REPO`. It decides by itself whether its
package is declared in REPO (a missing file means exit 0 and no output).

Contract:

- print one line `<pkg>: <current> -> <latest>` when a newer version exists;
- exit 0 when nothing is newer or the package is not declared, 10 when an update
  exists, 1 on error;
- never write files, commit, push, or deploy.
