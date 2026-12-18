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

For `sudo`, the account password is asked first. An empty Enter or a wrong
password moves on to an enrolled YubiKey touch; if no key is present, Howdy is
tried last. Face recognition is less secure
than a password and can be spoofed. YubiKey enrollment is initially empty; see
[yubikey.md](yubikey.md) for enrollment, OpenPGP provisioning, and commit signing.

Screen unlocking with `hyprlock` accepts **Howdy OR YubiKey touch OR password**.
hyprlock starts the PAM conversation as soon as the screen locks, so no key press
is needed to begin; the methods run one after the other, not concurrently:

- **Face only:** look at the camera once the screen is locked. A successful match
  unlocks immediately; no password is required.
- **Key only:** after Howdy fails/times out, touch the enrolled key when it
  flashes. No account password or FIDO PIN is required.
- **Password:** wait until the ring shows the password prompt, type the account
  password and press Enter. A missing camera/key or failed hardware match does not
  veto a valid password. A connected, untouched key delays that prompt until its
  touch wait ends; unplug it to skip that wait.
- If all methods fail, the screen stays locked. Empty input is ignored; it cannot
  authenticate as an empty password.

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
   password login on another VT and `sudo -k; sudo true`: the correct password
   should work. If a key is enrolled, press Enter on an empty password and confirm
   touch succeeds. Unplug the key and cover the camera; the correct password must
   still work. For screen unlock, test Enter with no
   input and a face match, then an enrolled key with the camera covered. With
   camera covered and key unplugged, the correct password must unlock; incorrect
   and empty passwords must keep the screen locked. Test all of these before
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

If face authentication fails, screen unlock tries the enrolled key, then the
account password. Sudo tries the password first, then the key, then face.
Graphical and tty login still accept the password. If a
greeter or PAM regression prevents access, use a password login on another VT, a password-based polkit
prompt, or the root shell kept open during testing to restore the previous
generation. Boot the prior generation if necessary.

Disk encryption is intentionally unchanged. A protected keyring does not encrypt
other files on the laptop, and local snapshots are not off-device backups.
