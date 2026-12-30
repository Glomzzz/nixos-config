# Ensures ~/.config/fcitx5/conf/phono.conf points to the Nix-managed Phono 0.2.x
# model and base dictionary while preserving any other GUI settings, custom extra
# dictionaries, and explicit user-selected format 3.0 model directories.
# Home Manager runs this after linkGeneration.

def has-manifest [dir: string]: nothing -> bool {
    ($dir != "") and (($dir | path join "manifest.json") | path exists)
}

def main [] {
    let config_home = ($env.XDG_CONFIG_HOME? | default ($env.HOME | path join ".config"))
    let data_home = ($env.XDG_DATA_HOME? | default ($env.HOME | path join ".local" "share"))
    let conf_dir = ($config_home | path join "fcitx5" "conf")
    let conf_file = ($conf_dir | path join "phono.conf")
    let managed_model = ($data_home | path join "phono" "models" "current")
    let managed_dict = ($data_home | path join "phono" "dictionaries" "base")

    let original = if ($conf_file | path exists) { open --raw $conf_file } else { "" }
    let lines = if $original == "" { [] } else { $original | lines }

    # First pass: inspect root-section ModelDirectory and [DictionaryDirectories] entries.
    mut section = ""
    mut model_idx = -1
    mut model_val = ""
    mut model_comment_idx = -1
    mut dict_header_idx = -1
    mut dict_end_idx = -1
    mut dict_values = []
    mut dict_max_key = -1

    for item in ($lines | enumerate) {
        let i = $item.index
        let line = $item.item
        let trimmed = ($line | str trim)
        if ($trimmed | str starts-with "[") and ($trimmed | str ends-with "]") {
            if ($section == "DictionaryDirectories") and ($dict_end_idx == -1) {
                $dict_end_idx = $i
            }
            $section = ($trimmed | str substring 1..-2)
            if ($section == "DictionaryDirectories") and ($dict_header_idx == -1) {
                $dict_header_idx = $i
            }
            continue
        }
        if $section == "" {
            if ($trimmed | str starts-with "ModelDirectory=") and ($model_idx == -1) {
                $model_idx = $i
                $model_val = ($trimmed | str replace -r '^ModelDirectory=' '' | str trim)
            } else if ($trimmed =~ '^#\s*ModelDirectory=') and ($model_comment_idx == -1) {
                $model_comment_idx = $i
            }
        } else if $section == "DictionaryDirectories" {
            if ($trimmed != "") and (not ($trimmed | str starts-with "#")) and ($trimmed | str contains "=") {
                let parts = ($trimmed | split row "=" -n 2)
                let k = ($parts | get 0 | str trim)
                let v = ($parts | get 1 | str trim)
                $dict_values = ($dict_values | append $v)
                if ($k =~ '^[0-9]+$') {
                    let n = ($k | into int)
                    if $n > $dict_max_key { $dict_max_key = $n }
                }
            }
        }
    }
    if ($dict_header_idx != -1) and ($dict_end_idx == -1) {
        $dict_end_idx = ($lines | length)
    }

    mut out = $lines

    # 1. Ensure ModelDirectory points to a valid format 3.0 package (containing manifest.json).
    let need_model_update = if $model_idx == -1 {
        true
    } else if $model_val == $managed_model {
        false
    } else {
        not (has-manifest $model_val)
    }

    if $need_model_update {
        let entry = $"ModelDirectory=($managed_model)"
        if $model_idx != -1 {
            $out = ($out | update $model_idx $entry)
        } else if $model_comment_idx != -1 {
            let before = ($out | slice 0..$model_comment_idx)
            let after = if ($model_comment_idx + 1) < ($out | length) { $out | slice ($model_comment_idx + 1).. } else { [] }
            $out = ($before | append $entry | append $after)
            if ($dict_header_idx != -1) and ($dict_header_idx > $model_comment_idx) {
                $dict_header_idx = $dict_header_idx + 1
                $dict_end_idx = $dict_end_idx + 1
            }
        } else {
            $out = ([$entry] | append $out)
            if $dict_header_idx != -1 {
                $dict_header_idx = $dict_header_idx + 1
                $dict_end_idx = $dict_end_idx + 1
            }
        }
    }

    # 2. Ensure the managed base dictionary is present in [DictionaryDirectories].
    if not ($dict_values | any {|v| $v == $managed_dict }) {
        if $dict_header_idx != -1 {
            # Insert right before any trailing blank lines at the end of the section.
            mut insert_at = $dict_end_idx
            while ($insert_at > ($dict_header_idx + 1)) and ((($out | get ($insert_at - 1)) | str trim) == "") {
                $insert_at = $insert_at - 1
            }
            let next_key = $dict_max_key + 1
            let entry = $"($next_key)=($managed_dict)"
            let before = ($out | slice 0..($insert_at - 1))
            let after = if $insert_at < ($out | length) { $out | slice $insert_at.. } else { [] }
            $out = ($before | append $entry | append $after)
        } else {
            if (not ($out | is-empty)) and ((($out | last) | str trim) != "") {
                $out = ($out | append "")
            }
            $out = ($out | append "[DictionaryDirectories]" | append $"0=($managed_dict)")
        }
    }

    let rendered = (($out | str join (char nl)) + (char nl))
    if $rendered == $original {
        return
    }

    mkdir $conf_dir
    let tmp = $"($conf_file).tmp.($nu.pid)"
    $rendered | save --raw --force $tmp
    ^chmod 0600 $tmp
    mv --force $tmp $conf_file
}
