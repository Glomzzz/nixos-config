#!/usr/bin/env -S nu --no-config-file
# rehash CRATE_DIR: rewrites the per-file sha256 values in a vendored crate's .cargo-checksum.json after a source
# patch, so cargo's directory-source check accepts the patched files. The package checksum (tied to Cargo.lock)
# is kept.

def main [crate: string] {
    let path = ($crate | path join ".cargo-checksum.json")
    let data = (open --raw $path | from json)
    mut files = {}
    for rel in ($data.files | columns) {
        $files = ($files | upsert $rel (open --raw ($crate | path join $rel) | hash sha256))
    }
    $data | upsert files $files | to json -r | save -f --raw $path
}
