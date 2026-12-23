## Shell Execution
- Execution shell is Nushell. Prefer native Nushell commands and structured pipelines (`ls`, `open`, `where`, `select`) for filesystem and data inspection.

## Commit Signing
- Do not run `jj sign` on a commit on its own, and do not sign when creating a commit. `jj git push` signs the commits together.

## Exposing a service on the tailnet
- Read `~/nixos-config/docs/tailnet-serve.md` first.
- Never use `tailscale funnel` (public internet), and never expose the proxy core's controller (9090) or dashboard.
- Changing a live host's serve configuration needs the user's approval.

## Saved rules
- Save a Plannotator rule (`add_rule`) only when it applies to every project. A rule about one project goes in that project's `AGENTS.md`.
