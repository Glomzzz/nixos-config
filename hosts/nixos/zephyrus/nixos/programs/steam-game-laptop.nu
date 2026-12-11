# steam-game-laptop: Steam launch wrapper. Use "steam-game-laptop %command%" as the launch option of a game
# that needs a fullscreen surface sized for the laptop panel. Dota 2 runs directly on the desktop Xwayland
# display; the other games run under Gamescope. @gamescope@ is filled in by Nix.

def xdg-data-home []: nothing -> string {
    let xdg = ($env | get -o XDG_DATA_HOME | default "")
    if $xdg != "" { $xdg } else { $"($env.HOME)/.local/share" }
}

# SteamAppId when set, otherwise STEAM_COMPAT_APP_ID, otherwise "".
def steam-app-id []: nothing -> string {
    let direct = ($env | get -o SteamAppId | default "")
    if $direct != "" { $direct } else { $env | get -o STEAM_COMPAT_APP_ID | default "" }
}

# Pins Dota 2's saved modes to the panel's native 2560x1600 fullscreen. Each file is replaced atomically;
# a failure is reported and the launch carries on.
def set-dota-video-modes [data_home: string] {
    let pattern = ($data_home | path join "Steam" "userdata" "*" "570" "local" "cfg" "video.txt")
    for video in (glob $pattern) {
        if (^test -f $video | complete | get exit_code) != 0 { continue }
        let tmp = (^mktemp $"--tmpdir=(($video | path dirname))" .video.txt.XXXXXX | str trim)
        let saved = (try {
            open --raw $video
            | str replace -a -r '("setting\.defaultres"[ \t]+)"[^"]*"' '$1"2560"'
            | str replace -a -r '("setting\.defaultresheight"[ \t]+)"[^"]*"' '$1"1600"'
            | str replace -a -r '("setting\.fullscreen"[ \t]+)"[^"]*"' '$1"1"'
            | str replace -a -r '("setting\.nowindowborder"[ \t]+)"[^"]*"' '$1"0"'
            | save -f --raw $tmp
            ^mv -f $tmp $video
            true
        } catch {
            ^rm -f $tmp
            false
        })
        if not $saved {
            print -e "steam-game-laptop: could not update Dota 2 video.txt; continuing"
        }
    }
}

# Sets Terraria's saved display to 2560x1600 borderless fullscreen. Terraria persists the DPI-scaled desktop
# size, which is 3840x2400 here.
def set-terraria-config [data_home: string] {
    let config = ($data_home | path join "Terraria" "config.json")
    if (^test -f $config | complete | get exit_code) != 0 { return }
    let tmp = (^mktemp $"--tmpdir=(($config | path dirname))" .config.json.XXXXXX | str trim)
    let saved = (try {
        open --raw $config
        | from json
        | upsert DisplayWidth 2560
        | upsert DisplayHeight 1600
        | upsert Fullscreen true
        | upsert WindowBorderless true
        | to json
        | save -f --raw $tmp
        ^mv -f $tmp $config
        true
    } catch {
        ^rm -f $tmp
        false
    })
    if not $saved {
        print -e "steam-game-laptop: could not update Terraria config; continuing"
    }
}

def --wrapped main [...args: string] {
    # Older system generations exported an NVIDIA ICD filename that no longer exists. Drop only that stale
    # override, so an already-running session can still start Gamescope.
    let vk_files = ($env | get -o VK_DRIVER_FILES | default "")
    if ($vk_files != "") and (not ($vk_files | path exists)) {
        hide-env VK_DRIVER_FILES
    }

    let app_id = (steam-app-id)
    let data_home = (xdg-data-home)
    mut game_args = $args

    match $app_id {
        "570" => {
            # Gamescope would separate Dota's IME windows from the desktop, so Dota runs on the Xwayland
            # display with fcitx. Both SDL2 and SDL3 driver hints are scoped to Dota here.
            load-env {SDL_IM_MODULE: "fcitx", XMODIFIERS: "@im=fcitx", SDL_VIDEODRIVER: "x11", SDL_VIDEO_DRIVER: "x11"}
            set-dota-video-modes $data_home
            # The game replaces this wrapper, so Gamescope is not used.
            let command = ($game_args | first)
            ^$command ...($game_args | skip 1) -w 2560 -h 1600 -fullscreen
            exit 0
        }
        "379430" => {
            # KCD's CryEngine launcher defaults to 1280x720 under Proton even when Gamescope exposes the panel.
            $game_args = ($game_args ++ ["-r_width" "2560" "-r_height" "1600" "-r_fullscreen" "1"])
        }
        "1862520" | "728880" => {
            $game_args = ($game_args ++ ["-screen-width" "2560" "-screen-height" "1440" "-screen-fullscreen" "1"])
        }
        "4001890" => {
            $game_args = ($game_args ++ ["-screen-width" "2560" "-screen-height" "1600" "-screen-fullscreen" "1"])
        }
        "105600" => {
            set-terraria-config $data_home
        }
        _ => {}
    }

    # Niri presents eDP-1 as 1707x1066 logical pixels at scale 1.5. The Wayland backend negotiates that
    # outer surface while the nested game stays at the panel's native 2560x1600 pixels.
    mut gamescope_args = ["--backend" "wayland" "--fullscreen" "--nested-width" "2560" "--nested-height" "1600" "--nested-refresh" "240" "--nested-unfocused-refresh" "60" "--force-windows-fullscreen" "--adaptive-sync"]
    # KCD trips a Gamescope input-thread abort with forced cursor grabbing, so that option stays off for KCD.
    if $app_id != "379430" {
        $gamescope_args = ($gamescope_args ++ ["--force-grab-cursor"])
    }
    ^"@gamescope@" ...$gamescope_args "--" ...$game_args
}
