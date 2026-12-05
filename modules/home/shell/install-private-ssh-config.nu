# Makes ~/.ssh/config a private regular file. Home Manager links it into the store, and OpenSSH rejects a config owned
# by the store build user, so a link is replaced with a copy of its target.
def main [] {
    let ssh_dir = ($env.HOME | path join ".ssh")
    let config_path = ($ssh_dir | path join "config")
    mkdir $ssh_dir
    ^chmod 700 $ssh_dir
    if ($config_path | path type) == "symlink" {
        let source_path = (^readlink -f $config_path | str trim)
        rm $config_path
        ^install -m 600 $source_path $config_path
    } else if ($config_path | path exists) {
        ^chmod 600 $config_path
    }
}
