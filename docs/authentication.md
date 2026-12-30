# Graphical login and the Login keyring

TTY1 shows SDDM's sddm-astronaut login screen: the planet wallpaper (without its
caption) behind a frosted-glass Catppuccin column on the left, with a clock,
user/session selection, and reboot/power controls. The column blurs the wallpaper
behind it (`PartialBlur`); the greeter runs at the same 1.5 scale as niri. Select **Niri** and sign in with the account password. The
theme remembers the last authenticated user; SDDM remembers the last session.
Autologin and empty login passwords are disabled.

The greeter runs on Wayland under the Weston kiosk compositor as the unprivileged
`sddm` user. After authentication, SDDM starts the packaged `niri-session`
desktop entry. There is no tty1 auto-launch hook. SDDM's `sddm` PAM service
includes the `login` stack, which passes the account password to GNOME Keyring.
Other VTs and SSH remain plain password/key-based recovery shells.

For `sudo`, Howdy is tried first. A missing camera or failed face match moves
on to the account password; an empty Enter or a wrong password then moves on
to an enrolled YubiKey touch. Face recognition is less secure
than a password and can be spoofed. YubiKey enrollment is initially empty; see
[yubikey.md](yubikey.md) for enrollment, OpenPGP provisioning, and commit signing.

Screen unlocking with Quickshell (`quickshell-lock`) accepts **Howdy OR YubiKey touch OR password**.
`lock-screen` launches `dotfiles/quickshell/lock/shell.qml` as `quickshell-lock.service`, which starts the PAM conversation as soon as the screen locks, so the password
prompt is shown immediately; the methods run one after the other, not concurrently:

- **Password:** type the account password and press Enter. A correct password
  unlocks immediately.
- **Face only:** press Enter on the empty password prompt while looking at the
  camera. The empty password fails without authenticating, then a successful
  Howdy match unlocks.
- **Key only:** cover the camera and press Enter on the empty password prompt;
  after Howdy fails/times out, touch the enrolled key when it flashes. No account
  password or FIDO PIN is required.
- An empty or wrong password falls through to Howdy, then to the key, before the
  prompt returns. If all methods fail, the screen stays locked. An empty password
  never authenticates by itself.
- A connected, untouched key can delay a retry after a failed Howdy; unplug it to
  skip that wait.

Login, SSH, `su`, and polkit do not depend on the camera or YubiKey. The polkit
helper keeps its upstream device sandbox. Face/key unlocking does not unlock a
separately locked GNOME Keyring, since no account password is supplied.

## Before activating

1. Verify you know the current account password. `passwd -S "$USER"` should
   report `P`, not `NP` or `L`. Use `passwd` interactively if needed.
2. With the current generation, verify enrollment: `sudo howdy test`. Enroll with
   `sudo howdy add` if needed; check the camera at `/dev/video2` and configure the
   IR emitter if required. Verify face authentication before relying on it;
   password fallback remains available.
3. Keep a root recovery shell open while testing PAM: `sudo -i`.
4. Build first, then use `sudo nixos-rebuild test --flake .#nixos`. Test a fresh
   password login on another VT. For `sudo -k; sudo true`, a face match should
   succeed first without a password or key. Cover the camera and let Howdy fail
   to reach the password prompt, where the correct password must work. If a key
   is enrolled, cover the camera and press Enter on an empty password to confirm
   touch succeeds. Unplug the key and cover the camera; the correct password must
   still work. For screen unlock, the password prompt should appear immediately
   and the correct password must unlock. With an empty Enter, a face match must
   unlock; with the camera covered, an empty Enter then touch must unlock with an
   enrolled key. With camera covered and key unplugged, incorrect and empty
   passwords must keep the screen locked. Test all of these before
   making the generation persistent. Save work and test from another VT or SSH:
   switching the display manager to SDDM may end the old desktop
   session. Test SDDM with an incorrect password (must reject), then a correct
   password (must start Niri and unlock the Login keyring). Log out and verify
   that SDDM returns; check readability on the laptop panel and any docked
   monitor. The greeter runs on Wayland under Weston; if it fails to start on
   NVIDIA, use Ctrl+Alt+F2 to reach a recovery console and restore the previous
   generation. Ctrl+Alt+F2 also opens a recovery console if the greeter fails.

Visual appearance and hardware login still require the interactive tests above.

## Set a non-empty keyring password

This is private, mutable user data, not a Nix option. No root privilege is needed
for your own keyring, but the interactive password prompt must be handled by you.
Do not paste your password into chat or put it in command arguments.

1. Open **Passwords and Keys** (`seahorse`).
2. In **Passwords**, right-click the **Login** keyring and choose **Change
   Password**. If its current password is empty, leave the old-password field
   blank. If it is already protected, enter its current password.
3. Set the new password to your **non-empty account login password**. Do not
   delete/recreate the keyring: that would discard stored secrets. Ensure Login
   is the default password keyring if applications used a different one.
4. After activating password login, log out completely (or reboot), then sign in
   with the account password. The Login keyring should unlock through PAM without
   a separate prompt. A mismatching keyring password requires manual unlocking.

Changing the configuration does not itself re-encrypt an existing empty-password
keyring. Complete these steps to protect its stored contents at rest.

## Recovery and limitations

Screen unlock prompts for the password first; an empty or wrong password tries
face, then the enrolled key. Sudo tries face first, then the password, then the
key.
Graphical and tty login still accept the password. If a
greeter or PAM regression prevents access, use a password login on another VT, a password-based polkit
prompt, or the root shell kept open during testing to restore the previous
generation. Boot the prior generation if necessary.

Disk encryption is intentionally unchanged. A protected keyring does not encrypt
other files on the laptop, and local snapshots are not off-device backups.
