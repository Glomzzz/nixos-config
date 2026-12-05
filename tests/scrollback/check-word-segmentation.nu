# Run with the packaged scrollback-word-broker and Nushell on PATH.
def main [] {
    let dir = (^mktemp -d | str trim)
    let nu_exe = $nu.current-exe
    let fixture = ($env.FILE_PWD | path join 'word-segmentation.nu')
    let result = (with-env {XDG_RUNTIME_DIR: $dir} {
        'synthetic stdin' | ^scrollback-word-broker run $nu_exe --no-config-file $fixture | complete
    })
    let clean = ((ls -a $dir | length) == 0)
    rm -rf $dir
    if $result.exit_code != 0 { error make {msg: $result.stderr} }
    let receipt = ($result.stdout | from json)
    if not $clean or ($receipt.directory | path exists) or ($'/proc/($receipt.pid)' | path exists) {
        error make {msg: 'viewer socket or cnws child was not cleaned up'}
    }
    print ($receipt | select cold warm | upsert cleanup true)
}
