# Common commands for the NixOS configuration.

set shell := ["nu", "-c"]

# Both hosts get the read token from sops-nix (/run/secrets/nix/github-read-token, decrypted from
# nixos-secrets shared/token.yaml with the host's own key), so the wrapper runs whenever that file
# or the older per-user ~/.config/nixos/github-read-token exists. Linux also wraps without either,
# because the wrapper then falls back to `gh`; on the Mac that fallback is absent, so the commands
# run unwrapped there.
gh_wrapper := "./scripts/with-github-token --"
gh_token_present := if path_exists("/run/secrets/nix/github-read-token") == "true" { "true" } else { path_exists(env("HOME") / ".config/nixos/github-read-token") }
gh := if os() == "macos" { if gh_token_present == "true" { gh_wrapper } else { "" } } else { gh_wrapper }

# Host selection follows the hardware this Justfile runs on: macOS is the Mac mini, and on
# Linux DMI identifies the Zephyrus laptop and the GeekPro desktop. Pass HOST explicitly on
# any other machine.
dmi_vendor := if os() == "linux" { trim(read("/sys/class/dmi/id/sys_vendor")) } else { "" }
dmi_product := if os() == "linux" { trim(read("/sys/class/dmi/id/product_name")) } else { "" }
detected_host := if os() == "macos" {
  "macmini"
} else if dmi_vendor == "ASUSTeK COMPUTER INC." {
  if replace(dmi_product, "GU605", "") != dmi_product { "nixos" } else { "unknown" }
} else if dmi_vendor == "LENOVO" {
  if dmi_product == "90X0005RCP" { "geekpro" } else { "unknown" }
} else {
  "unknown"
}
host_error := "unsupported hardware: " + dmi_vendor + " / " + dmi_product

# Non-CN fetches (cache.nixos.org, flake inputs, source tarballs) go through the local
# mihomo listener; CN mirrors and private ranges stay direct. Set DEPLOY_PROXY to use
# another proxy. Keep no_proxy_list in sync with modules/shared/nix-proxy-env.nix.
deploy_proxy := env_var_or_default("DEPLOY_PROXY", "http://127.0.0.1:20172")
no_proxy_list := "localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,mirrors.ustc.edu.cn"
export http_proxy := deploy_proxy
export https_proxy := deploy_proxy
export HTTP_PROXY := deploy_proxy
export HTTPS_PROXY := deploy_proxy
export no_proxy := no_proxy_list
export NO_PROXY := no_proxy_list

# Build the host without changing the active system: nixosConfigurations.HOST on Linux,
# darwinConfigurations.HOST on macOS.
build HOST=(if detected_host == "unknown" { error(host_error) } else { detected_host }):
  {{gh}} nix build "{{ if os() == "macos" { ".#darwinConfigurations." + HOST + ".system" } else { ".#nixosConfigurations." + HOST + ".config.system.build.toplevel" } }}" --no-link

# Fetch the inputs of the host's configuration as the invoking user first: the rebuild runs
# as root, and root has no SSH identity for the private shell-tools-nix input. Once the
# fetched sources are in the store, root reuses them instead of fetching them itself.
prefetch HOST=(if detected_host == "unknown" { error(host_error) } else { detected_host }):
  {{gh}} nix eval --raw "{{ if os() == "macos" { ".#darwinConfigurations." + HOST + ".system.drvPath" } else { ".#nixosConfigurations." + HOST + ".config.system.build.toplevel.drvPath" } }}" out> /dev/null

# Apply the configuration: nixos-rebuild on Linux, darwin-rebuild (.#macmini) on macOS.
deploy HOST=(if detected_host == "unknown" { error(host_error) } else { detected_host }): (prefetch HOST)
  {{gh}} sudo {{preserve_proxy}} {{ if os() == "macos" { "/run/current-system/sw/bin/darwin-rebuild switch --flake .#" + HOST } else { "nixos-rebuild switch --flake .#" + HOST } }}

# Evaluate the Mac mini (darwinConfigurations.macmini). This machine cannot build
# darwin packages, so this catches evaluation errors only. Run after every update.
check-mac:
  {{gh}} nix eval --raw ".#darwinConfigurations.macmini.system.drvPath"

# Mac mini. Concord runs on the Mac itself (modules/darwin/concord.nix), so 127.0.0.1:20172
# there is its own proxy and build, deploy and mac-bootstrap on the Mac use it directly. The two
# tunnel recipes below are only for a first activation or a rollback, when the Mac has no working
# local proxy yet: they forward this laptop's proxy to the same port over ssh.
mac_host := env_var_or_default("MAC_HOST", "192.168.1.4")
mac_tunnel_socket := "/tmp/macmini-tunnel.sock"
preserve_proxy := "--preserve-env=NIX_CONFIG,http_proxy,https_proxy,HTTP_PROXY,HTTPS_PROXY,no_proxy,NO_PROXY"

# On the laptop: forward the Mac's 127.0.0.1:20172 to this laptop's proxy, in the background (one key touch).
mac-tunnel:
  ^ssh -f -N -M -S {{mac_tunnel_socket}} -o ControlPersist=no -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -R 20172:127.0.0.1:20172 "glom@{{mac_host}}"

# On the laptop: close the tunnel.
mac-tunnel-stop:
  ^ssh -S {{mac_tunnel_socket}} -O exit "glom@{{mac_host}}"

# First activation on a fresh Mac, before darwin-rebuild is installed: runs the darwin-rebuild of
# the locked nix-darwin input. Start it with
# `/nix/var/nix/profiles/default/bin/nix shell --inputs-from . nixpkgs#just nixpkgs#nushell -c just mac-bootstrap`
# (a fresh Mac's fish has no nix on PATH, so the recipe falls back to that absolute path too).
mac-bootstrap:
  {{gh}} sudo {{preserve_proxy}} (which nix | get 0?.path | default "/nix/var/nix/profiles/default/bin/nix") run --inputs-from . "nix-darwin#darwin-rebuild" -- switch --flake ".#macmini"

# Format every tracked .nix file in place with nixfmt, through treefmt (the flake's formatter). `nix fmt -- --fail-on-change`
# formats the same way and also exits 1 when it had to change a file.
format:
  {{gh}} nix fmt

# Update all inputs, or one input: `just upgrade nixpkgs`.
update: && check-mac
  {{gh}} nix flake update

upgrade NAME: && check-mac
  {{gh}} nix flake update {{NAME}}

# Check or update pinned packages: `just update-pkgs check`, `just update-pkgs update plannotator`.
update-pkgs *ARGS:
  scripts/update-pkgs/run.nu {{ARGS}}

history:
  sudo nix profile history --profile /nix/var/nix/profiles/system

repl:
  {{gh}} nix repl -f flake:nixpkgs

clean:
  sudo nix profile wipe-history --profile /nix/var/nix/profiles/system --older-than 30d

gc:
  sudo nix-collect-garbage --delete-older-than 30d

# Scan the full git history (all refs) for credentials. Values are redacted. gitleaks comes from this flake's
# locked nixpkgs (--inputs-from .), the same on every machine.
scan-secrets:
  nix run --inputs-from . nixpkgs#gitleaks -- git --redact --no-banner --log-opts=--all --exit-code 1 .

# Scan the changes of a jj revision (default: the working-copy change) for credentials; values are redacted. jj runs no
# hooks and stages nothing in git, so this is the check to run before `jj commit`. A range works too: `just scan-jj 'master..@'`.
scan-jj REV="@":
  jj diff --git --context 0 -r "{{REV}}" | nix run --inputs-from . nixpkgs#gitleaks -- stdin --redact --no-banner --exit-code 1

# Pin only after this running generation has been verified on the hardware.
pin-known-good:
  sudo nix-store --add-root /nix/var/nix/gcroots/known-good-nixos --realise (^readlink -f /run/current-system | str trim)
