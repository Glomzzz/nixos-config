#!/usr/bin/env -S nu --no-config-file
# Render pi credentials and provider base URLs into a runtime directory.
# Usage: pi-render-secrets [OUT_DIR]   (default: $XDG_RUNTIME_DIR/pi, else ~/.local/state/pi)
# The input is the plaintext document sops-nix installs from nixos-secrets (PI_SECRETS_FILE,
# default /run/secrets/pi/apikey.json), so this never touches the YubiKey.
# Writes only to OUT_DIR. Prints counts, never values.

# Reads the pi section, writes auth.json and models.json into OUT, then links them when asked.
def render [out: string, data_path: string, tmpl: string] {
    let d = (open $data_path)
    let have = ($d | describe | str starts-with "record") and ("keys" in ($d | columns)) and ("base_urls" in ($d | columns))
    if not $have { error make {msg: "pi secrets must have keys and base_urls"} }

    # auth.json: the shape pi reads (provider -> {type, key}).
    let keys = ($d | get keys)
    let auth = {
        skillw: {type: "api_key", key: ($keys | get -o skillw)},
        "s2a-cld": {type: "api_key", key: ($keys | get -o "s2a-cld")},
        "s2a-mnm": {type: "api_key", key: ($keys | get -o "s2a-mnm")},
        "s2a-opg": {type: "api_key", key: ($keys | get -o "s2a-opg")},
        "s2a-oai": {type: "api_key", key: ($keys | get -o "s2a-oai")},
    }
    # models.json: the tracked template with the two base URLs filled in (no argv secrets).
    let urls = ($d | get base_urls)
    # pi's Anthropic client appends /v1/messages itself; the Google client uses its base as given.
    let s2a = ($urls | get sub2api | str trim --right --char '/')
    # Only providers the template still declares get a base URL: an upsert on a missing path would
    # recreate a provider the template dropped, with a base URL and no models.
    let base = {
        skillw: ($urls | get -o skillw)
        "s2a-cld": $s2a
        "s2a-mnm": $s2a
        # OpenAI-compatible clients append /chat/completions, so sub2api's OpenAI surface needs /v1.
        "s2a-opg": $"($s2a)/v1"
        "s2a-oai": $"($s2a)/v1"
    }
    let doc = (open --raw $tmpl | from json)
    let provs = ($base | columns | reduce -f $doc.providers {|name, acc|
        if ($name in ($acc | columns)) {
            $acc | upsert $name ($acc | get $name | upsert baseUrl ($base | get $name))
        } else {
            $acc
        }
    })
    let models = ($doc | upsert providers $provs)

    $auth | to json -i 2 | save -f $"($out)/auth.json.tmp"
    $models | to json -i 2 | save -f $"($out)/models.json.tmp"
    ^chmod 600 $"($out)/auth.json.tmp" $"($out)/models.json.tmp"
    ^mv -f $"($out)/auth.json.tmp" $"($out)/auth.json"
    ^mv -f $"($out)/models.json.tmp" $"($out)/models.json"
    print $"rendered 2 files into ($out)"
}

def main [out_arg?: string] {
    let home = ($env | get -o HOME | default "")
    let out = if $out_arg != null { $out_arg } else {
        let runtime = ($env | get -o XDG_RUNTIME_DIR | default "")
        if $runtime != "" { $"($runtime)/pi" } else { $"($home)/.local/state/pi" }
    }
    let secrets = ($env | get -o PI_SECRETS_FILE | default "/run/secrets/pi/apikey.json")
    let tmpl = ($env | get -o PI_MODELS_TEMPLATE | default $"($home)/nixos-config/dotfiles/pi/agent/models.json.tmpl")

    if not ($secrets | path exists) {
        print -e $"no pi secrets at ($secrets)"
        exit 1
    }
    ^mkdir -p $out
    ^chmod 700 $out
    try { render $out $secrets $tmpl } catch {|e|
        print -e $e.msg
        exit 1
    }

    # Optional: point the agent directory at the fresh copies. A failed render never reaches
    # this point, so the previous links stay in place.
    let agent = ($env | get -o PI_AGENT_DIR | default "")
    if $agent != "" {
        ^ln -sfn $"($out)/auth.json" $"($agent)/auth.json"
        ^ln -sfn $"($out)/models.json" $"($agent)/models.json"
        print $"linked into ($agent)"
    }
}
