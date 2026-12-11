# Common commands for the NixOS configuration.

set shell := ["nu", "-c"]

gh := "./scripts/with-github-token --"

# Non-CN fetches (cache.nixos.org, flake inputs, source tarballs) go through the local
# mihomo listener; CN mirrors and private ranges stay direct. Set DEPLOY_PROXY to use
# another proxy. Keep no_proxy_list in sync with modules/services/nixos/selector4nix.nix.
deploy_proxy := env_var_or_default("DEPLOY_PROXY", "http://127.0.0.1:20172")
no_proxy_list := "localhost,127.0.0.1,::1,10.0.0.0/8,172.16.0.0/12,192.168.0.0/16,100.64.0.0/10,mirrors.ustc.edu.cn"
export http_proxy := deploy_proxy
export https_proxy := deploy_proxy
export HTTP_PROXY := deploy_proxy
export HTTPS_PROXY := deploy_proxy
export no_proxy := no_proxy_list
export NO_PROXY := no_proxy_list

# Build the host without changing the active system.
build HOST="nixos":
  {{gh}} nix build ".#nixosConfigurations.{{HOST}}.config.system.build.toplevel" --no-link

# Apply the configuration.
deploy:
  {{gh}} sudo --preserve-env=NIX_CONFIG,http_proxy,https_proxy,HTTP_PROXY,HTTPS_PROXY,no_proxy,NO_PROXY nixos-rebuild switch --flake .

# Evaluate the Mac mini (darwinConfigurations.macmini). This machine cannot build
# darwin packages, so this catches evaluation errors only. Run after every update.
check-mac:
  {{gh}} nix eval --raw ".#darwinConfigurations.macmini.system.drvPath"

# Mac mini. Until mihomo runs on the Mac, its 127.0.0.1:20172 is this laptop's mihomo, forwarded
# over ssh by `just mac-tunnel` (run on the laptop). The recipes below run on the Mac and keep the
# proxy variables above, so they need that tunnel. The token wrapper reads
# ~/.config/nixos/github-read-token there too.
mac_host := env_var_or_default("MAC_HOST", "192.168.1.4")
mac_tunnel_socket := "/tmp/macmini-tunnel.sock"
preserve_proxy := "--preserve-env=NIX_CONFIG,http_proxy,https_proxy,HTTP_PROXY,HTTPS_PROXY,no_proxy,NO_PROXY"

# On the laptop: forward the Mac's 127.0.0.1:20172 to this mihomo, in the background (one key touch).
mac-tunnel:
  ^ssh -f -N -M -S {{mac_tunnel_socket}} -o ControlPersist=no -o ExitOnForwardFailure=yes -o ServerAliveInterval=30 -R 20172:127.0.0.1:20172 "glom@{{mac_host}}"

# On the laptop: close the tunnel.
mac-tunnel-stop:
  ^ssh -S {{mac_tunnel_socket}} -O exit "glom@{{mac_host}}"

# First activation, before darwin-rebuild is installed: runs the darwin-rebuild of the
# locked nix-darwin input. Start it with `nix shell --inputs-from . nixpkgs#just nixpkgs#nushell -c just mac-bootstrap`.
mac-bootstrap:
  {{gh}} sudo {{preserve_proxy}} (which nix | get 0.path) run --inputs-from . "nix-darwin#darwin-rebuild" -- switch --flake ".#macmini"

# Build the Mac mini system without activating it.
mac-build:
  {{gh}} nix build ".#darwinConfigurations.macmini.system" --no-link

# Activate the Mac mini system.
mac-deploy:
  {{gh}} sudo {{preserve_proxy}} /run/current-system/sw/bin/darwin-rebuild switch --flake ".#macmini"

# Format every .nix file in place with alejandra (the flake's formatter).
format:
  {{gh}} nix fmt -- .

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

# Scan the full git history (all refs) for credentials. Values are redacted.
scan-secrets:
  nix run nixpkgs#gitleaks -- git --redact --no-banner --log-opts=--all --exit-code 1 .

# Scan only staged changes, the same check as the pre-commit hook.
scan-staged:
  nix run nixpkgs#gitleaks -- git --redact --no-banner --staged --exit-code 1 .

# Use the versioned hooks in .githooks (run once per clone).
hooks:
  git config core.hooksPath .githooks

# Pin only after this running generation has been verified on the hardware.
pin-known-good:
  sudo nix-store --add-root /nix/var/nix/gcroots/known-good-nixos --realise (^readlink -f /run/current-system | str trim)
