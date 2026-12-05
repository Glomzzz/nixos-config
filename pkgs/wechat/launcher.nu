# wechat: starts WeChat with the input method that is running (ibus, otherwise fcitx).
# @wrapped@ is replaced by the package build with the real binary, and @qtPlugins@ is filled in by Nix.

def --wrapped main [...args: string] {
    let xmodifiers = ($env | get -o XMODIFIERS | default "")
    if ($xmodifiers =~ 'ibus') {
        load-env {QT_IM_MODULE: "ibus", GTK_IM_MODULE: "ibus", IBUS_USE_PORTAL: "1"}
    } else {
        let existing = ($env | get -o QT_PLUGIN_PATH | default "")
        let plugin_path = (if $existing == "" { "@qtPlugins@" } else { $"@qtPlugins@:($existing)" })
        load-env {XMODIFIERS: "@im=fcitx", QT_IM_MODULE: "fcitx", GTK_IM_MODULE: "fcitx", SDL_IM_MODULE: "fcitx", GLFW_IM_MODULE: "ibus", QT_PLUGIN_PATH: $plugin_path}
    }
    exec "@wrapped@" ...$args
}
