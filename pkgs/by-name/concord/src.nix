{ fetchFromGitHub }:
# Release tag v0.1.0+3 of concord-net/concord; the core (package.nix in this directory) and its Tailscale library
# (../concord-tsnet/package.nix) build from this one tree.
fetchFromGitHub {
  owner = "concord-net";
  repo = "concord";
  # Commit of tag v0.1.0+3.
  rev = "62ba5f98e7de41dc517dc0166fa4b15f241a26c4";
  hash = "sha256-EZF4AE/n2ZgxDtv7wnlTFDZLFoImy+IpU0CGK7JcL1s=";
}
