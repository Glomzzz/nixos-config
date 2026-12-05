# Home Manager activation for the Android emulator. Forces the software GPU in advancedFeatures.ini and in each AVD's
# config.ini, and links the host libraries the emulator loads from its own lib64 directory. The @...@ values are store
# paths and names filled in by Nix.

const LIB_LINKS = [
    {source: "@libpng@", name: "libpng16.so.16"}
    {source: "@libxkbfile@", name: "libxkbfile.so.1"}
    {source: "@libbsd@", name: "libbsd.so.0"}
]

# Rewrites FILE, keeping every line that does not match PATTERN and then appending EXTRA. The file is owner-only.
def rewrite-without [file: string, pattern: string, extra: list<string>] {
    let kept = (if ($file | path exists) {
        open --raw $file | lines | where {|line| not ($line =~ $pattern) }
    } else {
        []
    })
    let body = ($kept | append $extra | str join (char nl))
    $"($body)(char nl)" | save --force --raw $file
    ^chmod 600 $file
}

def main [] {
    let home = $env.HOME
    let android_dir = ($home | path join ".android")
    mkdir $android_dir
    rewrite-without ($android_dir | path join "advancedFeatures.ini") '^(Vulkan|GLDirectMem|ForceSwiftshader|ForceGpuSoftware)[[:space:]]*=' ["ForceSwiftshader = on"]

    # Android Studio currently creates AVDs under XDG config. Force existing AVDs onto the software renderer so they
    # stop picking the crashing host/gfxstream Vulkan path on startup.
    for avd_root in [($home | path join ".config" ".android" "avd") ($home | path join ".android" "avd")] {
        if ($avd_root | path exists) {
            for avd_config in (^find $avd_root -maxdepth 2 -type f -name config.ini | lines) {
                rewrite-without $avd_config '^hw\.gpu\.mode=' ["hw.gpu.mode=software"]
            }
        }
    }

    # Recent emulator builds expect these libraries from their own $ORIGIN/lib64 search path. Link them into the SDK
    # tree so Android Studio and direct CLI launches resolve the same way.
    let lib64 = ($home | path join "Android" "Sdk" "emulator" "lib64")
    if ($lib64 | path exists) {
        for lib_link in $LIB_LINKS {
            let lib_source = $lib_link.source
            ^ln -sfn $lib_source ($lib64 | path join $lib_link.name)
        }
    }
}
