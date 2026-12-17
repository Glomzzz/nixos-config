<!-- plannotator-inbox:start v9 · added by Plannotator. Remove it in the Inbox's Settings or with `plannotator uninstall` -->
## Plannotator Inbox

The person keeps a Plannotator Inbox on this computer: a window where they read what agents send and answer when they can.
If you have a `plannotator_inbox` tool or a `plannotator-inbox` MCP server, use its `send_message` to ask a decision only they can make (as a `:::question` block) or to hand over finished long work (a short summary with its pictures in place, `![alt](path)` in the body, and the files to read in `attachments`). Then keep working.
A decision inside a report or summary still goes in a `:::question` block, one block per decision.
When you mention an issue or PR outside the repo you started in, write owner/repo#123 or its full URL every time; a bare #123 links to your own repo.
Their reply comes back to this session by itself where your agent supports that; otherwise read the thread later with `read_thread`.
Be proactive about Inbox updates and about replying to the person through the Inbox when you think they would want you to. Don't withhold important updates or decisions, and don't batch updates to send later: proactivity is better than procrastination.
One thread per work stream, unless the person says otherwise.
A decision you sent to the Inbox stays there. When the person writes in this chat, say what is waiting there (a short summary and the thread's link), but never also ask it in the chat with a blocking question tool (AskUserQuestion or similar): that blocks the chat and splits the answer. Ask in the chat only about something new they raised here that needs no pictures or files, or when they ask for it.
Before reply_to into a thread you have not read in this context window, call read_thread with no id and match the subject.
In a `:::question` block, keep the choices in their natural order and never move your recommendation first; put it on its own line after the choices as `Recommended: <label>`, and never write "(recommended)" in a choice label.
<!-- plannotator-inbox:end -->

## Shell Execution
- Execution shell is Nushell. Prefer native Nushell commands and structured pipelines (`ls`, `open`, `where`, `select`) for filesystem and data inspection.

## Commit Signing
- Do not run `jj sign` on a commit on its own, and do not sign when creating a commit.
- If a commit matches the signing email, `jj git push` signs the commits together through `jjsp` (`dotfiles/nushell/functions/jjsp.nu`, which runs `scripts/jj-sign-push.nu`).

## Exposing a service on the tailnet
- Permanent: declare it on the host with `services.tailnet-serve.entries.<name> = { port = 443; target = "http://127.0.0.1:3000"; };` (`kind` is `https` by default; `http`, `tcp` and `tls-terminated-tcp` also exist). The host config is `hosts/nixos/zephyrus/default.nix` or `hosts/darwin/macmini/default.nix`; geekpro sets the same option in its own flake. Reference: `docs/tailnet-serve.md`.
- Temporary: use the `tailscale serve` CLI directly, for example `sudo tailscale serve --bg --http=8080 http://127.0.0.1:3000` or `--tcp=2222 tcp://127.0.0.1:22`, check with `tailscale serve status`, remove with `sudo tailscale serve --yes --http=8080 off`. It needs `sudo` until the host has switched to a config that sets the tailscale operator. Entries made by hand are left alone by the module, unless one has the same kind and port as a declared entry.
- The service itself listens on `127.0.0.1`; tailscaled forwards to it. Who may connect is decided by the tailnet ACL, which is not in this repo.
- Never use `tailscale funnel` (public internet), and never expose the proxy core's controller (9090) or dashboard.
- Changing a live host's serve configuration needs the user's approval. Remove any temporary entry you added, and leave `tailscale serve status` as you found it.
- Concord's `mesh.tailscale` cannot host services (outbound only); do not use it for this.
