#!/usr/bin/env -S nu --no-config-file
# Check the desktop client's Linux release, including rebuilds under the same version.
# The manifest hashes the AppImage. Prefetch Antigravity.tar.gz separately for the overlay.
def main [repo: string] {
    let file = $"($repo)/overlays/antigravity-hub.nix"
    if not ($file | path exists) { return }
    let pin = (open --raw $file | parse --regex '(?m)^\s*(?<key>version|buildId) = "(?<value>[0-9.]+)";' | transpose -r -d)
    let current = $"($pin.version)-($pin.buildId)"

    let url = 'https://antigravity-hub-auto-updater-974169037036.us-central1.run.app/manifest/latest-x64-linux.yml'
    let manifest = (^curl --max-time 60 -fsSL $url | from yaml)
    let release = ($manifest.files.0.url | parse --regex '/antigravity-hub/(?<version>\d+\.\d+\.\d+)-(?<build>\d+)/linux-x64/' | first)
    if $release.version != $manifest.version {
        error make {msg: 'antigravity-hub: inconsistent Linux release manifest'}
    }
    let latest = $"($release.version)-($release.build)"
    if $current == $latest { return }
    print $"antigravity-hub: ($current) -> ($latest); report only, prefetch the Linux tarball"
    exit 10
}
