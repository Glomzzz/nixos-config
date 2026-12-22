{ fetchFromGitHub }:
# Release tag v0.1.1+3 of concord-net/concord; the core (package.nix in this directory) and its Tailscale library
# (../concord-tsnet/package.nix) build from this one tree.
fetchFromGitHub {
  owner = "concord-net";
  repo = "concord";
  # Commit of tag v0.1.1+3.
  rev = "fcd534e14290150415c52bff02509ad330499105";
  hash = "sha256-V/K8Lrfhw3JV3mN5k7OjaNe0g5injjuaxn7ujqJBA20=";
}
