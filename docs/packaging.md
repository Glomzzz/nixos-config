# Nix package specification

This is the rule set for every derivation this repository defines itself: packages under `pkgs/`, overrides of nixpkgs packages under `overlays/`, and the small script packages that live next to a module. People and coding agents follow the same rules. [AGENTS.md](../AGENTS.md) requires agents to read this file before they touch `pkgs/` or `overlays/`.

**MUST** rules are checked at review. **SHOULD** rules may be broken for a reason; write the reason in the file header.

> Migration note. Packages live in `pkgs/by-name/` and `pkgs/default.nix` finds them (migration phase 1a, see [Migration status](structure.md#migration-status)). `pkgs.writeNuApplication` exists (phase 2, step 4). The builds and overrides of nixpkgs packages that are not packages of this repository are in `overlays/`: the patched nushell (`overlays/nushell/`) and the `yubikey-touch-detector` override. The copies of nixpkgs packages that had caught up are already gone (phase 1c).

## 1. Where a package lives

| What it is | Where | Built with |
|---|---|---|
| A program with its own source, a prebuilt release, or anything used by two or more modules or covered by a test | `pkgs/by-name/<name>/package.nix` | the normal nixpkgs builders |
| First-party source code | `pkgs/by-name/<name>/` with `src/`, `Cargo.lock` and so on beside `package.nix` | the normal nixpkgs builders |
| A Nushell script that exactly one module runs | next to that module | `pkgs.writeNuApplication` (no entry in `pkgs/`) |
| A generated text file such as shell completions | in the module that uses it | `mkNuDerivation` (`lib/mk-nu-derivation.nix`) or `pkgs.runCommand` |
| A change to a package nixpkgs already has | `overlays/` | `overrideAttrs`, see section 2 |

The attribute name, the directory name and `pname` are the same string. One package per directory, and `pkgs/default.nix` makes every directory that holds a `package.nix` an attribute by calling it with `callPackage` and no arguments. Nothing is registered by hand. Everything the package needs (patches, lock files, wrapper scripts, a vendored header) goes in that directory and nowhere else.

Two packages that build from one source (`concord-proxy` and `concord-tsnet`) share it through a helper file in the first package's directory (`pkgs/by-name/concord-proxy/src.nix`), which the second reads with `callPackage ../concord-proxy/src.nix {}`. The source is not an attribute of its own.

A package whose `package.nix` needs an argument (`graalvm-oracle` takes the JDK release, `ffmpeg91` takes `ffmpeg` from the layer below) is declared in `pkgs/variants.nix` with `callPackage` and its arguments, and its directory name is listed in `bases` there so that discovery skips it. Several variants point at the same `package.nix`; do not copy the file.

A Nushell script is built with `pkgs.writeNuApplication { name; runtimeInputs ? []; file or text; substitutions ? {}; meta ? {}; }`. It writes an executable `bin/<name>` that starts with the system's `nushell` and has `runtimeInputs` on `PATH`; `substitutions` replaces each key (such as `"@mountPoint@"`) in the script text. The function is `lib/write-nu-application.nix`, and `overlays/write-nu-application.nix` adds it to the package set. In a module use `pkgs.writeNuApplication`; in a package under `pkgs/by-name/` take `writeNuApplication` as an argument. Do not import the file by path.

A package that is only a source, a hash or a helper for another package is not a package. Keep it in a `let` binding or in `passthru` of the package that needs it.

## 2. Shadowing nixpkgs

An overlay entry with the name of a nixpkgs package replaces that package for every consumer, and it hides the binary cache. Therefore:

- **MUST NOT** add a package with the same name and the same version as nixpkgs. Use nixpkgs'. A copy of a nixpkgs file that has drifted behind it is the most common mistake.
- **MUST** use `overrideAttrs` or `.override` on nixpkgs' derivation when the change is small (a patch, a flag, a newer `src`). Put it in `overlays/` and state in the header why it exists and when it can be deleted.
- **MAY** keep a full local definition when it is newer than nixpkgs or built a different way (a prebuilt binary, another feature set). The header names the nixpkgs file it was based on and what differs.
- **MUST NOT** replace a library package that other packages link against (`ffmpeg`, `openssl`). The new ABI rebuilds every consumer. Expose a new attribute instead, as `ffmpeg91` does, and use it only where a person runs it.
- When nixpkgs catches up, delete the local package. `just update-pkgs check` and a version comparison against the locked nixpkgs are how to notice.

## 3. Writing the file

Use `finalAttrs`, not `rec`. Write the version and the hash as plain literals so that the updater can rewrite them.

```nix
# One or two sentences: what this is, why it is not nixpkgs' version, and when this file can go.
{
  lib,
  rustPlatform,
  fetchFromGitHub,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "example";
  version = "1.2.3";

  src = fetchFromGitHub {
    owner = "owner";
    repo = "example";
    tag = "v${finalAttrs.version}";
    hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  };

  cargoHash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";

  strictDeps = true;
  __structuredAttrs = true;

  meta = {
    description = "What it does, without a leading article and without the package name";
    homepage = "https://example.org";
    changelog = "https://github.com/owner/example/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "example";
  };
})
```

Required:

- **MUST** have a header comment that says why the package is local.
- **MUST** set `pname` and `version` explicitly. A pre-release uses `0.1.0-unstable-YYYY-MM-DD`.
- **MUST** use `tag` when upstream has a tag, `rev` otherwise, and an SRI `hash`. Never `sha256 = "..."` and never `lib.fakeHash` left in the file.
- **MUST** set `strictDeps = true`.
- **SHOULD** set `__structuredAttrs = true`. Drop it only with a comment that names what breaks.
- **MUST** call `runHook preX` and `runHook postX` in every hand-written phase.
- **MUST** fill `meta`: `description`, `homepage`, `license`, `mainProgram` for anything with a binary, and `platforms` when the package does not build everywhere. Add `changelog` when upstream has one. Do not add `maintainers`.
- **SHOULD** keep `doCheck = false` out of the file. If tests cannot run in the sandbox, disable the single test and say why, as `cloudflared.nix` does.
- **MUST NOT** download anything at build time. Fixed-output fetchers are the only network access.

Format with `just format` (nixfmt) before you commit. Comments explain why, in full sentences.

## 4. Prebuilt binaries and several platforms

A package that unpacks a vendor release follows `bun.nix`:

- Keep one fetcher per system in `passthru.sources.${system}`. `src` selects from it and throws on an unsupported system.
- Derive `meta.platforms` from the keys: `platforms = builtins.attrNames finalAttrs.passthru.sources`.
- **MUST** set `meta.sourceProvenance = [ lib.sourceTypes.binaryNativeCode ]`.
- On Linux use `autoPatchelfHook`. On macOS set `dontStrip = true` for Mach-O binaries and re-sign the binary if you edit it.
- Hashes for the other platforms are refreshed by `update-pkgs` (section 7), because the machine that runs the update cannot build for macOS.

The Mac mini cannot build packages itself and has no usable toolchain. A package for it must be a prebuilt binary or must build with nixpkgs' toolchain; confirm with `just check-mac`, which evaluates it.

## 5. No import-from-derivation

Import-from-derivation (IFD) means evaluation has to build something first: `builtins.readFile "${finalAttrs.src}/..."`, `cargoLock.lockFile = "${src}/Cargo.lock"`, `importCargoLock` on a fetched file, `import` of a derivation output.

- **MUST NOT** use it in a new package. Commit `Cargo.lock` next to `package.nix`, use `cargoHash` or `vendorHash`, and write a value that upstream keeps in a file (a revision, for example) into `package.nix` and refresh it with the updater.
- A package that cannot avoid it **MUST** say so in its header. The Mac mini then needs that source path in its store before it can evaluate the configuration, and it cannot fetch from GitHub reliably, so the source has to be pushed to it from the laptop. `fff-emacs-helper` and `jj-bond` are the current cases.

## 6. Patches

- A patch lives in the package directory. A patch that belongs to a module lives next to that module. There is no shared `patches/` directory.
- Name it for the change (`popup-parent-offset.patch`), not for the package.
- The first lines of the patch say why, link the upstream issue or pull request, and name the condition under which it can be deleted.
- Take upstream commits with `fetchpatch` and a pinned hash instead of copying them.
- A patch that stops applying after an update is fixed in the same change as the update.

## 7. Updates

Every package is reachable by the updater, `scripts/update-pkgs/run.nu`. A new package is not finished until it is in one of these:

- `AUTO`: nix-update can read the source (a GitHub release, a tag, or the head of a branch through `version-of`). Add flags in `flags-of` when needed. A package that is a `symlinkJoin` or another wrapper exposes `pname`, `version` and `src` through `passthru`, which is where nix-update looks and which does not change the derivation. A pre-release version is written `0-unstable-YYYY-MM-DD`, because that is the form nix-update writes back.
- `ADAPTED`: only an adapter in `scripts/update-pkgs/adapters/` can read the version source (a web page, a commit pinned together with another repository, a tag that needs rewriting). The adapter reports a newer version and `update` does not apply it, so the file is edited by hand; the comment above the list gives the reason for each package.
- `WRAPPERS`: the package only adds a desktop entry to another package and has no pin of its own.

A package that pins a hash per platform is also listed in `other-systems`. `just update-pkgs check <name>` must run without error for the package, and for an `AUTO` package `just update-pkgs update <name>` must leave it building.

`passthru.updateScript = nix-update-script {}` is welcome for packages whose source nix-update can read.

## 8. Checks before you commit

1. `just format` leaves no diff.
2. The package builds: `nix build .#<name>` builds it alone (the flake exports every package that is available on the system), and `just build` builds the laptop.
3. Anything that reaches a shared module or a package with `darwin` in `meta.platforms`: `just check-mac`.
4. `just update-pkgs check <name>` runs without error for the package.
5. A new source-built package builds twice with the same result (`nix build --rebuild`), or the header says why it does not.
6. The commit changes one package, or says why several belong together. Commits are unsigned jj commits; signing happens when you push (see AGENTS.md).

## 9. Checklist for reviewing a package

- Is it in the right place (section 1), and is the name the directory name?
- Does it shadow nixpkgs without a reason (section 2)?
- `finalAttrs`, literal `version` and `hash`, `strictDeps`, `meta` complete?
- Any IFD, any network access at build time (sections 3 and 5)?
- Are the patches in the package directory with a reason and a removal condition?
- Is there an updater route (section 7)?
- Does `just check-mac` still pass?
