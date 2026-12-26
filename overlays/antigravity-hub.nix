# Keep the Antigravity desktop client current on the two x86_64 Linux hosts.
# Remove this override once nixpkgs ships 2.43.1 or newer. Keep its Electron packaging intact.
final: prev:
let
  version = "2.43.1";
  buildId = "4643048328658944";
  system = prev.stdenv.hostPlatform.system;
in
{
  antigravity-hub =
    if system != "x86_64-linux" || prev.lib.versionAtLeast prev.antigravity-hub.version version then
      prev.antigravity-hub
    else
      prev.antigravity-hub.overrideAttrs (
        finalAttrs: old: {
          inherit version;
          src =
            finalAttrs.passthru.sources.${system} or (throw "antigravity-hub: unsupported system ${system}");
          # Google renamed the Electron binary. Keep the path used by nixpkgs' Wayland wrapper.
          postInstall = (old.postInstall or "") + ''
            ln -s antigravity-app "$out/share/antigravity/antigravity"
          '';
          passthru = old.passthru // {
            inherit buildId;
            sources.x86_64-linux = final.fetchurl {
              url = "https://storage.googleapis.com/antigravity-public/antigravity-hub/${finalAttrs.version}-${buildId}/linux-x64/Antigravity.tar.gz";
              hash = "sha256-Ku1ZvFvoxQ32s7dQC6ebhz3M132AhgbofOVPGXHM5Eo=";
            };
          };
          meta = old.meta // {
            platforms = builtins.attrNames finalAttrs.passthru.sources;
          };
        }
      );
}
