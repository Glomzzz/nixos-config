# Self-contained regression tests for modules/home/desktop/sync-phono-config.nu.
# Run with: nu --no-config-file tests/phono/run.nu
use std/assert

def run-sync [script: path, home: path, xdg_config: path, xdg_data: path] {
    with-env {HOME: $home, XDG_CONFIG_HOME: $xdg_config, XDG_DATA_HOME: $xdg_data} {
        let r = (^$nu.current-exe --no-config-file $script | complete)
        assert equal $r.exit_code 0 $r.stderr
    }
}

def main [] {
    let root = (^mktemp -d | str trim)
    let home = ($root | path join home)
    let xdg_config = ($home | path join .config)
    let xdg_data = ($home | path join .local share)
    let conf_file = ($xdg_config | path join fcitx5 conf phono.conf)
    let managed_model = ($xdg_data | path join phono models current)
    let managed_dict = ($xdg_data | path join phono dictionaries base)
    let script = ($env.FILE_PWD | path join .. .. modules home desktop sync-phono-config.nu)

    mkdir $managed_model $managed_dict
    '{}' | save ($managed_model | path join manifest.json)
    '{}' | save ($managed_dict | path join manifest.json)

    # 1. Fresh host: creates phono.conf with managed model and base dictionary.
    run-sync $script $home $xdg_config $xdg_data
    let fresh = (open --raw $conf_file)
    assert str contains $fresh $"ModelDirectory=($managed_model)\n"
    assert str contains $fresh $"[DictionaryDirectories]\n0=($managed_dict)\n"

    # 2. Idempotent on repeated activation.
    run-sync $script $home $xdg_config $xdg_data
    assert equal (open --raw $conf_file) $fresh

    # 3. Upgrading from 0.1.x: replaces legacy v2.2 model (no manifest.json), adds base dict, keeps tuning.
    let legacy_model = ($xdg_data | path join phono models phonop2c_v2_2_base_w8a8_model)
    mkdir $legacy_model
    '{}' | save ($legacy_model | path join config.json)
    $"# Enable Phono model\n# Enabled=True\nModelDirectory=($legacy_model)\nPageSize=9\n\n# [DefaultDictionary/English]\n# Enabled=True\n"
    | save --raw --force $conf_file
    run-sync $script $home $xdg_config $xdg_data
    let migrated = (open --raw $conf_file)
    assert str contains $migrated $"ModelDirectory=($managed_model)\n"
    assert str contains $migrated "PageSize=9\n"
    assert str contains $migrated $"[DictionaryDirectories]\n0=($managed_dict)\n"
    assert not ($migrated | str contains "phonop2c_v2_2_base_w8a8_model")

    # 4. Existing custom extra dictionary and custom format 3.0 model are preserved.
    let custom_model = ($root | path join custom-model)
    let custom_dict = ($root | path join custom-dict)
    mkdir $custom_model $custom_dict
    '{}' | save ($custom_model | path join manifest.json)
    '{}' | save ($custom_dict | path join manifest.json)
    $"ModelDirectory=($custom_model)\nBeamSize=5\n\n[DictionaryDirectories]\n0=($custom_dict)\n\n[DefaultDictionary/English]\nEnabled=False\n"
    | save --raw --force $conf_file
    run-sync $script $home $xdg_config $xdg_data
    let custom = (open --raw $conf_file)
    assert str contains $custom $"ModelDirectory=($custom_model)\n"
    assert str contains $custom "BeamSize=5\n"
    assert str contains $custom $"[DictionaryDirectories]\n0=($custom_dict)\n1=($managed_dict)\n"
    assert str contains $custom "[DefaultDictionary/English]\nEnabled=False\n"

    # Second run keeps custom setup unchanged without duplicating managed_dict.
    run-sync $script $home $xdg_config $xdg_data
    assert equal (open --raw $conf_file) $custom

    # 5. Commented-out ModelDirectory gets uncommented right below the comment.
    "# Model package directory\n# ModelDirectory=\nShowPreedit=True\n" | save --raw --force $conf_file
    run-sync $script $home $xdg_config $xdg_data
    let uncommented = (open --raw $conf_file)
    assert str contains $uncommented $"# ModelDirectory=\nModelDirectory=($managed_model)\nShowPreedit=True\n"
    assert str contains $uncommented $"[DictionaryDirectories]\n0=($managed_dict)\n"

    rm -r $root
    print 'phono: ok'
}
