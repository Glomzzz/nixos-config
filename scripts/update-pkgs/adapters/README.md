# Adapters

An adapter handles a package that nix-update cannot read, such as a version
published on a web page or in a manifest. run.sh calls `adapters/<pkg>.sh`
for packages that need one. None exist yet.

Contract for an adapter `adapters/<pkg>.sh REPO`:

- print one line `<pkg>: <current> -> <latest>`;
- exit 0 when nothing is newer, 10 when an update exists, 1 on error;
- never commit, push, or deploy.
