{
  description = "Glom's Flake configuration";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager = {
      url = "github:nix-community/home-manager/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # macOS hosts (darwinConfigurations). nix-darwin supports Apple silicon only.
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-secrets.url = "github:Glomzzz/nixos-secrets";
    # Nix substituter proxy (see modules/nixos/services/selector4nix.nix). It keeps
    # its own nixpkgs pin so its binary cache entries match.
    selector4nix.url = "github:StarryReverie/selector4nix";
    # Prebuilt nix-index database, for comma (modules/home/programs/cli/linux.nix). nix-alien takes the same input,
    # so the lock holds one revision of it.
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Follows the main nixpkgs, so the lock holds one copy less.
    nix-alien-source = {
      url = "github:thiagokokada/nix-alien";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nix-index-database.follows = "nix-index-database";
    };
    # Current stable Rust toolchains. nixpkgs' rustc lags stable, and some crates (jj-bond's
    # ratzgo) need a newer one. Used by pkgs/by-name/jj-bond through the overlay below.
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Official nushell completion modules (custom-completions/<command>), read by
    # modules/home/shell/nushell.nix. nu_scripts has no flake.nix, so it is a plain source input.
    nu-scripts = {
      url = "github:nushell/nu_scripts";
      flake = false;
    };
    # Pinned to PR #452, which adds compositor-side scaling for X11 clients.
    # Release 0.8.2 in nixpkgs derives one X-wide scale as the *minimum* of all
    # output scales and then positions each XRandR output at niri's logical
    # coordinate while sizing it in native pixels. Those two coordinate spaces
    # disagree whenever the scales differ, so the X rectangles overlap and no
    # X11 client can tell which monitor its window is on. This revision makes
    # the X screen a uniform multiple of niri's logical space instead, which is
    # what allows per-monitor scaling to work at all; see
    # hardware/zephyrus/gpu for the scale that goes with it.
    #
    # Pinned by revision rather than tracking a branch: this is an unmerged PR,
    # so its head can be rebased or force-pushed out from under us.
    #
    # Remove this input once PR #452 is merged and in a nixpkgs release (still open on 2026-12-18): delete it here, and
    # in modules/home/desktop/niri/host.nix use pkgs.xwayland-satellite instead, keeping or dropping its
    # popup-parent-offset patch depending on whether the release already behaves as that patch's test expects.
    xwayland-satellite = {
      url = "github:Supreeeme/xwayland-satellite/d10a015a9423c360d723ab7d65f824db662cbbd7";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "";
    };
    # StepAI shell-tools packages, used only by geekpro (hosts/nixos/geekpro): aiknowledge,
    # stepai-bootstrap, stepai-zp and stepai-gcc11. The repository is private and is fetched over
    # SSH from jihulab.com; see docs/stepai.md.
    shell-tools-nix = {
      url = "git+ssh://git@jihulab.com/shaotian/shell-tools-nix.git";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    inputs@{
      nixpkgs,
      home-manager,
      nix-darwin,
      nixos-secrets,
      ...
    }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      pkgsFor =
        system:
        import nixpkgs {
          inherit system;
          config.allowUnfree = true;
        };
    in
    {
      # `nix fmt` formats the tracked .nix files with nixfmt, through treefmt (nixpkgs' own wrapper, so no extra input).
      # The walker is jj's because this repository is a jj repository: git's index does not list files jj has just added.
      formatter = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
        in
        pkgs.treefmt.withConfig {
          runtimeInputs = [
            pkgs.nixfmt
            pkgs.jujutsu
          ];
          settings = {
            tree-root-file = "flake.nix";
            walk = "jujutsu";
            on-unmatched = "debug";
            formatter.nixfmt = {
              command = "nixfmt";
              includes = [ "*.nix" ];
              # `cachix use` writes these two and would write them back unformatted.
              excludes = [
                "cachix.nix"
                "cachix/**"
              ];
            };
          };
        }
      );

      # `nix develop`: the tools this repository's recipes and hooks call, from the locked nixpkgs. The Justfile runs
      # under nu, and gitleaks is the secret scanner behind `just scan-jj` and `just scan-secrets`.
      devShells = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
        in
        {
          default = pkgs.mkShell {
            packages = with pkgs; [
              just
              nushell
              gitleaks
              statix
              deadnix
              nixd
            ];
          };
        }
      );

      # `nix flake check`: the self-contained tests under tests/ (Linux only; see tests/default.nix).
      checks = forAllSystems (system: import ./tests { pkgs = pkgsFor system; });

      # Package overlay for other flakes: the packages under ./pkgs on top of nixpkgs (overlays/default.nix).
      overlays.default = (import ./overlays { inherit inputs; }).default;

      # Check or update the pinned packages declared in this repository, or in another
      # repository through -C. See scripts/update-pkgs/run.nu.
      apps = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
          nu = pkgs.nushell;
          update-pkgs = pkgs.writeTextFile {
            name = "update-pkgs";
            executable = true;
            destination = "/bin/update-pkgs";
            text = ''
              #!${nu}/bin/nu --no-config-file
              $env.PATH = ("${
                pkgs.lib.makeBinPath [
                  nu
                  pkgs.coreutils
                  pkgs.curl
                  pkgs.git
                  pkgs.gnugrep
                  pkgs.nix
                ]
              }" | split row ":" | append $env.PATH)
              def --wrapped main [...args: string] {
                  ^${nu}/bin/nu --no-config-file ${inputs.self}/scripts/update-pkgs/run.nu ...$args
              }
            '';
          };
        in
        {
          update-pkgs = {
            type = "app";
            program = "${update-pkgs}/bin/update-pkgs";
          };
        }
      );

      # Every package this repository defines (pkgs/by-name and pkgs/variants.nix) that is available on the system,
      # so `nix build .#<name>` builds one without a host configuration.
      packages = forAllSystems (
        system:
        let
          pkgs = (pkgsFor system).extend inputs.self.overlays.default;
          inherit (pkgs) lib;
          names = builtins.attrNames ((import ./pkgs) pkgs pkgs);
        in
        lib.filterAttrs (_: lib.meta.availableOn pkgs.stdenv.hostPlatform) (
          lib.genAttrs names (name: pkgs.${name})
        )
      );

      # Shared host modules for other flakes that bring their own hardware. `shared` is
      # the NixOS host settings every machine uses (hosts/nixos/shared.nix, without the
      # Zephyrus host in hosts/nixos/zephyrus); `hardware-common` is the
      # hardware-independent set that every hardware directory imports.
      nixosModules = {
        shared = ./hosts/nixos/shared.nix;
        hardware-common = ./hardware/common;
      };

      nixosConfigurations = {
        nixos =
          let
            system = "x86_64-linux";
            hostname = "nixos";
            username = "glom";
            sensitive = nixos-secrets.sensitive.identities.${username};
            inherit (nixos-secrets) secretFiles;
            specialArgs = {
              inherit hostname;
              inherit username;
              inherit system;
              inherit inputs;
              inherit secretFiles;
              inherit (sensitive) usernameFull email;
            };
          in
          nixpkgs.lib.nixosSystem {
            inherit specialArgs;
            inherit system;
            modules = [
              ./hosts/nixos/zephyrus
              home-manager.nixosModules.home-manager
            ];
          };

        # The GeekPro-17IRR desktop. Its hardware, desktop modules and StepAI workstation
        # configuration live in hosts/nixos/geekpro; the StepAI packages come from the private
        # shell-tools-nix flake input (see docs/stepai.md).
        geekpro =
          let
            system = "x86_64-linux";
            hostname = "geekpro";
            username = "glom";
            sensitive = nixos-secrets.sensitive.identities.${username};
            inherit (nixos-secrets) secretFiles;
            specialArgs = {
              inherit hostname;
              inherit username;
              inherit system;
              inherit inputs;
              inherit secretFiles;
              inherit (sensitive) usernameFull email;
            };
          in
          nixpkgs.lib.nixosSystem {
            inherit specialArgs;
            inherit system;
            modules = [
              ./hosts/nixos/geekpro
              home-manager.nixosModules.home-manager
            ];
          };
      };

      darwinConfigurations = {
        macmini =
          let
            system = "aarch64-darwin";
            # The machine name (LocalHostName, so mac-mini.local over mDNS), matching the tailnet name
            # mac-mini that ssh-proxy-mac-mini and the SMB mount look up. The config name stays macmini.
            hostname = "mac-mini";
            username = "glom";
            sensitive = nixos-secrets.sensitive.identities.${username};
            inherit (nixos-secrets) secretFiles;
            specialArgs = {
              inherit
                hostname
                username
                system
                inputs
                secretFiles
                ;
              inherit (sensitive) usernameFull email;
            };
          in
          nix-darwin.lib.darwinSystem {
            inherit specialArgs;
            modules = [
              ./hosts/darwin/macmini
              home-manager.darwinModules.home-manager
            ];
          };
      };
    };
}
