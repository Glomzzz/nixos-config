# Phono for Fcitx5

[Phono](https://github.com/phono-project/phono-fcitx5-addon) provides local
neural Pinyin and Shuangpin input, with libime dictionary candidates as a
fallback. No cloud service is needed.

## Packaging and configuration

- `pkgs/by-name/phono-fcitx5-addon/package.nix` builds release **0.2.0** from source against the
  flake's Fcitx5 and libime, applies `keep-loaded-engine-on-cancel.patch` (so a
  keystroke arriving during the initial ~3.7 s model + base-dictionary load does
  not discard the newly created engine), and runs the upstream sandbox unit and
  addon test suite during `checkPhase` (without a model; model inference is
  tested separately with `PHONO_TEST_MODEL_DIR` and `PHONO_TEST_DICTIONARY_DIR`).
- `pkgs/by-name/phono-core/package.nix` packages the upstream **0.2.0 x86_64 Linux binary SDK**
  pinned by the addon's `ci/core-sdk.json`. It includes ExecuTorch and third-party
  license notices. `autoPatchelfHook` fixes its runtime library paths for NixOS.
  The addon links to this separate store package instead of copying the SDK's
  shared library into its own output.
- `pkgs/by-name/phono-model/package.nix` and `pkgs/by-name/phono-dict-base/package.nix`
  package the format 3.0 Beta01 RVQ96 model (`beta01-rvq96-3`, CC BY-NC 4.0) and
  the recommended format 1.0 SQLite base dictionary (`base-v3-3`, 2,066,707
  entries, GPL-3.0-only) from
  [afirelily/Phono-P2C](https://huggingface.co/afirelily/Phono-P2C). Both
  archives use ZIP Zstandard (method 93) compression and are unpacked at build
  time with Python 3.14's `zipfile`.
- `pkgs/default.nix` exposes all four packages through the host overlay. They
  are also flake packages: `nix build --no-link .#phono-fcitx5-addon`,
  `.#phono-core`, `.#phono-model`, or `.#phono-dict-base`.
- `scripts/update-pkgs/adapters/phono-p2c.nu` checks `afirelily/Phono-P2C`'s
  `channels/stable.json` during `just update-pkgs check` and reports newer
  recommended model or dictionary revisions for the current `phono-core` minor
  series.
- `modules/home/desktop/fcitx5.nix` adds Phono and
  `qt6Packages.fcitx5-chinese-addons` (required punctuation/fullwidth modules)
  to Home Manager's Fcitx addon bundle, links the model and base dictionary to
  `~/.local/share/phono/models/current` and
  `~/.local/share/phono/dictionaries/base`, and runs
  `modules/home/desktop/sync-phono-config.nu` on activation. The managed profile
  contains `phono` and `phono-shuangpin`, after `keyboard-us`. Rime is not
  installed or configured.

Phono Pinyin is the default Chinese method, and Right Shift remains the only
Chinese/English toggle. Punctuation and fullwidth hotkeys are explicitly empty
so the new modules do not capture application shortcuts. Input-method cycling
shortcuts remain disabled; use the tray menu to select a method, or run:

```bash
fcitx5-remote -s phono
# Alternatively:
fcitx5-remote -s phono-shuangpin
```

To make Shuangpin the permanent default, change `DefaultIM=phono` to
`DefaultIM=phono-shuangpin` in the managed profile in `fcitx5.nix`; GUI profile
changes will be replaced on activation. Shuangpin defaults to Xiaohe; choose
another scheme in Phono's settings if needed.

In Chinese punctuation mode, `.` produces the fullwidth full stop `．` (U+FF0E)
instead of `。` (U+3002). Home Manager manages
`~/.local/share/fcitx5/punctuation/punc.mb.zh_CN`, preserving all other upstream
punctuation mappings. This table is shared by Phono Pinyin and Shuangpin;
English-mode punctuation is unchanged. After deploying, restart
`fcitx5-daemon` to reload the table.

The former Rime schemas, spelling/punctuation overrides, and deployment hook
have been removed. Existing Rime user dictionaries and generated files under
`~/.local/share/fcitx5/rime/` are left on disk, but Phono does not use them.
Home Manager removes its old managed schema links on activation.

## Model, base dictionary, and configuration

The format 3.0 Beta01 model and format 1.0 base SQLite dictionary are packaged
in Nix (`pkgs/by-name/phono-model` and `pkgs/by-name/phono-dict-base`) and
linked by Home Manager to stable user paths:

- Model: `~/.local/share/phono/models/current` (`manifest.json`, `bins/`, `vocabs/`)
- Base dictionary: `~/.local/share/phono/dictionaries/base` (`manifest.json`, `dictionary.sqlite3`)

`~/.config/fcitx5/conf/phono.conf` stays a writable local file so settings can
be tuned from `fcitx5-configtool`. On Home Manager activation,
`modules/home/desktop/sync-phono-config.nu` ensures `ModelDirectory` points to a
valid format 3.0 directory (migrating empty or legacy v2.2 paths to
`~/.local/share/phono/models/current`, while preserving any explicit user-chosen
format 3.0 model directory) and ensures `~/.local/share/phono/dictionaries/base`
is listed under `[DictionaryDirectories]` (while keeping any extra custom
dictionaries and all other tuning).

After deploying with `just deploy`, restart the managed Fcitx daemon with
`systemctl --user restart fcitx5-daemon` (or log out and back in) so Fcitx5
loads the updated `libphono.so` and synced `phono.conf`.

User dictionaries and history live under `~/.local/share/fcitx5/phono/`,
separate from Rime's data; XDG directory overrides are respected. On first use
of 0.2.0, Phono automatically migrates `learning.json` into `user.sqlite3`
(leaving the original file untouched) and encodes user words for model recall in
the background (Hybrid mode by default, combining model and rule recall). Phono
can read text before the cursor for local context-aware inference; disable
**Use surrounding text from applications** in its settings if undesired.

## Build and checks

```bash
nix build --no-link .#phono-core .#phono-fcitx5-addon .#phono-model .#phono-dict-base
nu --no-config-file tests/phono/run.nu
just update-pkgs check phono-core phono-fcitx5-addon phono-model phono-dict-base
```

Model inference and live Wayland applications should still be checked
interactively after deploying.

When updating the addon, check its `ci/core-sdk.json` for a required SDK version
change and check `afirelily/Phono-P2C`'s `channels/stable.json` (or run
`just update-pkgs check`) to keep `phono-core`, `phono-model`, and
`phono-dict-base` aligned on the same `encoding_id`.
