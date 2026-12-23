# The `codex` the Plannotator Inbox finds on its PATH. Plain codex defaults to a Sub2API provider
# (modules/shared/codex-default.nix), and Codex hands out the ChatGPT token only while the active
# provider is openai, so voice input's `codex app-server` needs the override. `exec` keeps the
# process: the Inbox kills the child it spawned.
def --wrapped main [...args] {
    # Not only the first argument: the Inbox puts its own -c options before `app-server`.
    if "app-server" in $args {
        exec @codex@ -c 'model_provider="openai"' ...$args
    }
    exec @codex@ ...$args
}
