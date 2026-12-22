# Keep the daemon and CLI on the latest stable release across NixOS and macOS.
# Remove this override when the locked nixpkgs ships Tailscale 1.106.7 or newer.
final: prev:
let
  version = "1.106.7";
in
{
  tailscale =
    if prev.lib.versionAtLeast prev.tailscale.version version then
      prev.tailscale
    else
      prev.tailscale.overrideAttrs (
        finalAttrs: _: {
          inherit version;
          src = final.fetchFromGitHub {
            owner = "tailscale";
            repo = "tailscale";
            tag = "v${finalAttrs.version}";
            hash = "sha256-0fFPkP7hytkOu9AYaIQ+3AgLQ5Bxn+7mk3fOWh9bnlQ=";
          };
          vendorHash = "sha256-PDsbDN69ydj47TglvkmNDVDIqYGZP3FRLUtTd4ou+kk=";
        }
      );
}
