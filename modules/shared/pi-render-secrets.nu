#!/usr/bin/env -S nu --no-config-file
# Refresh Pi and the Sub2API-only Codex profiles from one snapshot of the shared template.
# Usage: pi-render-secrets [OUT_DIR]   (default: $XDG_RUNTIME_DIR/pi, else ~/.local/state/pi)
# The input is the plaintext document sops-nix installs from nixos-secrets (PI_SECRETS_FILE,
# default /run/secrets/pi/apikey.json), so this never touches the YubiKey.
# Writes only to OUT_DIR. Prints counts, never values.

# Codex requires agent instructions. Keep the bundled definition for known
# models; other models use only the standard shell agent's instructions.
def codex-model [model: record, priority: int, bundled: list, fallback: string] {
    let native = ($bundled | where slug == $model.id | get -o 0 | default {base_instructions: $fallback})
    let levels = ($model.thinkingLevelMap? | default {} | values)
    let efforts = ([none minimal low medium high xhigh max] | where {|level| $level in $levels } | each {|level|
        {effort: $level, description: $"($level) reasoning effort"}
    })
    $native | merge {
        slug: $model.id, display_name: $model.name, priority: $priority,
        context_window: $model.contextWindow, input_modalities: $model.input,
        supported_reasoning_levels: $efforts, shell_type: shell_command,
        visibility: list, supported_in_api: true, support_verbosity: false,
        truncation_policy: {mode: tokens, limit: 10000}, experimental_supported_tools: [],
        prefer_websockets: false, use_responses_lite: false
    }
}

def render-codex [providers: record, endpoint: string, template: string, stage: string, out: string] {
    let groups = ($providers | transpose id spec | where id =~ '^sub2api-[a-z0-9-]+$')
    if ($groups | is-empty) { return [] }
    # Do not consult the user's existing Codex configuration or cached models.
    let bundled = (with-env {CODEX_HOME: $stage} { ^codex debug models --bundled | from json | get models })
    let fallback = ($bundled | where {|m| $m.tool_mode? == null and ($m.base_instructions? | is-not-empty) } | first | get base_instructions)
    let cat = (which cat | first | get path)
    mut files = []
    for group in $groups {
        let id = $group.id
        if ($group.spec.models | is-empty) { continue }
        let models = ($group.spec.models | enumerate | each {|m| codex-model $m.item ($m.index + 1) $bundled $fallback })
        {models: $models} | to json -r | save $"($stage)/($id).json"
        # Quote substitutions as TOML strings. No key value goes into a profile.
        $template
        | str replace -a '@provider@' $id
        | str replace '"@model@"' ($models.0.slug | to json -r)
        | str replace '"@catalog@"' ($"($out)/($id).json" | to json -r)
        | str replace '"@endpoint@/v1"' ($"($endpoint)/v1" | to json -r)
        | str replace '"@cat@"' ($cat | to json -r)
        | str replace '"@keyPath@"' ($"/run/secrets/pi/keys/($id)" | to json -r)
        | from toml | to toml | save $"($stage)/($id).config.toml"
        # Publish the catalog before the profile that points at it.
        $files = ($files | append [$"($id).json" $"($id).config.toml"])
    }
    $files
}

def link-codex [from: string, dir: string] {
    mkdir $dir
    let profiles = (ls $from | get name | path basename | where $it ends-with '.config.toml')
    for name in $profiles { ^ln -sfn $"($from)/($name)" $"($dir)/($name)" }
    # Remove our own links to profiles that no longer exist.
    for f in (ls -a $dir | where type == symlink | get name) {
        if ($f | path basename) not-in $profiles and ((^readlink $f) | str starts-with $"($from)/") { rm $f }
    }
}

def render [out: string, data_path: string, tmpl: string, codex_tmpl: string, stage: string] {
    let d = (open $data_path)
    let have = ($d | describe | str starts-with "record") and ("keys" in ($d | columns)) and ("base_urls" in ($d | columns))
    if not $have { error make {msg: "pi secrets must have keys and base_urls"} }

    # Only providers present in the template can receive credentials. Pi's
    # Anthropic client adds /v1 itself; the Responses client does not.
    let doc = (open --raw $tmpl | from json)
    let sub2api = ($d.base_urls.sub2api | str trim --right --char '/')
    mut auth = {}
    mut provs = $doc.providers
    for name in ($doc.providers | columns) {
        let provider = ($doc.providers | get $name)
        let base = if $name == 'skillw' {
            $d.base_urls.skillw
        } else if $name =~ '^sub2api-[a-z0-9-]+$' {
            if $provider.api == 'anthropic-messages' { $sub2api } else { $"($sub2api)/v1" }
        } else { continue }
        $provs = ($provs | upsert $name ($provider | upsert baseUrl $base))
        $auth = ($auth | upsert $name {type: 'api_key', key: ($d.keys | get -o $name)})
    }
    let models = ($doc | upsert providers $provs)

    # Finish parsing and generating both clients before replacing any files.
    let dest = ($out | path join codex)
    let pending = ($stage | path join codex)
    mkdir $pending $dest
    let files = (render-codex $provs $sub2api (open --raw $codex_tmpl) $pending $dest)
    $auth | to json -i 2 | save $"($stage)/auth.json"
    $models | to json -i 2 | save $"($stage)/models.json"
    for name in $files {
        ^chmod 600 $"($pending)/($name)"
        ^mv -f $"($pending)/($name)" $"($dest)/($name)"
    }
    # Drop stale menus if a group lost its final model or was removed.
    let managed = '^(s2a|sub2api)-[a-z0-9-]+\.(json|config\.toml)$'
    for name in (ls $dest | each {|f| $f.name | path basename } | where $it =~ $managed) {
        if $name not-in $files { rm ($dest | path join $name) }
    }
    for name in [auth.json models.json] {
        ^chmod 600 $"($stage)/($name)"
        ^mv -f $"($stage)/($name)" $"($out)/($name)"
    }
    print $"refreshed Pi and (($files | length) // 2) Codex profiles"
}

def main [out_arg?: string] {
    let home = ($env | get -o HOME | default "")
    let out = if $out_arg != null { $out_arg | path expand } else {
        let runtime = ($env | get -o XDG_RUNTIME_DIR | default "")
        if $runtime != "" { $"($runtime)/pi" } else { $"($home)/.local/state/pi" }
    }
    let secrets = ($env | get -o PI_SECRETS_FILE | default "/run/secrets/pi/apikey.json")
    let root = $"($home)/nixos-config/dotfiles"
    let tmpl = ($env | get -o PI_MODELS_TEMPLATE | default $"($root)/shared/models.json.tmpl")
    let codex_tmpl = ($env | get -o CODEX_PROFILE_TEMPLATE | default $"($root)/codex/profile.toml.tmpl")

    if not ($secrets | path exists) {
        print -e $"no pi secrets at ($secrets)"
        exit 1
    }
    ^mkdir -p $out
    ^chmod 700 $out
    let stage = (^mktemp -d $"($out)/.render.XXXXXXXX" | str trim)
    try { render $out $secrets $tmpl $codex_tmpl $stage } catch {|e|
        rm -r $stage
        print -e $e.msg
        exit 1
    }
    rm -r $stage

    # Optional: point the agent directory at the fresh copies. A failed render never reaches
    # this point, so the previous links stay in place.
    let agent = ($env | get -o PI_AGENT_DIR | default "")
    if $agent != "" {
        ^ln -sfn $"($out)/auth.json" $"($agent)/auth.json"
        ^ln -sfn $"($out)/models.json" $"($agent)/models.json"
        print $"linked into ($agent)"
    }

    # The same for Codex: CODEX_DIR/<provider>.config.toml is what `codex -p <provider>` reads.
    let codex = ($env | get -o CODEX_DIR | default "")
    if $codex != "" { link-codex ($out | path join codex) $codex }
}
