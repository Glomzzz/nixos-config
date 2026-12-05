# Removes the Pinyin configs that fcitx5 no longer reads. Home Manager runs this from its activation.
def main [] {
    let conf = ($env.HOME | path join ".config" "fcitx5" "conf")
    for name in ["pinyin.conf" "cloudpinyin.conf"] {
        rm --force ($conf | path join $name)
    }
}
