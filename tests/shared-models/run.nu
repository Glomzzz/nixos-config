# Offline: nix build .#checks.x86_64-linux.shared-models --no-link
# A second render reads the edited checkout, not a newly built derivation.
use std/assert

def check-menus [out: path, expected: record] {
    let pi = (open ($out | path join models.json)).providers
    assert equal $pi.skillw.models.0.id $expected.skillw.models.0.id
    let groups = ($expected | transpose id spec | where id =~ '^sub2api-' | where {|g| ($g.spec.models | is-not-empty) })
    let profiles = (glob $"($out)/codex/*.config.toml")
    let auth = (open ($out | path join auth.json))
    assert equal ($auth | columns | sort) ($expected | columns | sort)
    assert ($pi | columns | all {|id| not ($id | str starts-with 's2a-') })
    assert equal ($profiles | length) ($groups | length)
    for g in $groups {
        let profile = (open ($out | path join codex $"($g.id).config.toml"))
        let ids = ($g.spec.models | get id)
        assert equal ($pi | get $g.id | get models.id) $ids
        assert equal $profile.model $ids.0
        assert equal $profile.model_provider $g.id
        let provider = ($profile.model_providers | get $g.id)
        assert equal $provider.base_url 'http://127.0.0.1:1/v1'
        assert equal $provider.auth.args [$"/run/secrets/pi/keys/($g.id)"]
        # Parse the generated catalog using Codex itself, without a real key.
        $profile | update model_providers ($profile.model_providers | upsert $g.id ($provider | reject auth)) | save -f ($env.CODEX_HOME | path join config.toml)
        assert equal (^codex debug models | from json | get models.slug) $ids
    }
}

def main [] {
    let home = (mktemp -d)
    let out = ($home | path join runtime)
    let tmpl = ($home | path join models.json.tmpl)
    let secrets = ($home | path join fixture.json)
    let original = (open --raw dotfiles/shared/models.json.tmpl | from json)
    {keys: {}, base_urls: {skillw: 'http://127.0.0.1:2', sub2api: 'http://127.0.0.1:1/'}} | save $secrets
    let sample = ($original.providers.sub2api-claude.models.0 | update id 'fixture-model')
    let added = ($original | update providers.sub2api-claude.models ([$sample] ++ $original.providers.sub2api-claude.models))
    let removed = ($original | reject providers.sub2api-minimax)
    let stale = ($out | path join codex s2a-oai.config.toml)
    mkdir ($stale | path dirname)
    touch $stale
    let pi_only = {providers: {skillw: $original.providers.skillw}}
    with-env {
        HOME: $home, CODEX_HOME: $home, PI_SECRETS_FILE: $secrets, PI_MODELS_TEMPLATE: $tmpl,
        CODEX_PROFILE_TEMPLATE: ('dotfiles/codex/config.toml' | path expand), PI_AGENT_DIR: ''
    } {
        for doc in [$original $added $pi_only $removed] {
            $doc | to json | save -f $tmpl
            ^nu --no-config-file modules/shared/pi-render-secrets.nu $out
            check-menus $out $doc.providers
        }
        'invalid' | save -f $tmpl
        let failure = (^nu --no-config-file modules/shared/pi-render-secrets.nu $out | complete)
        assert ($failure.exit_code != 0)
        check-menus $out $removed.providers
    }
    rm -r $home
}
