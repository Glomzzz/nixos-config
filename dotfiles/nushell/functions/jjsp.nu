# Signs and pushes unpushed jj commits (scripts/jj-sign-push.nu). Arguments go to the script
# unchanged, for example: jjsp 'master@origin..@-' --dry-run
def --wrapped jjsp [...args: string] {
    ^nu --no-config-file ($env.HOME | path join nixos-config scripts jj-sign-push.nu) ...$args
}
