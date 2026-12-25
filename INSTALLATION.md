# Installation & Rollback Guide — Dell Inspiron 13z 5323 Linux Drivers

> [!IMPORTANT]
> **Target Hardware Exclusivity:** Every installer enforces a DMI guard matching `Inspiron 5323`. Do **not** run these installers on any other laptop (such as an ASUS development workstation).

---

## 1. Prerequisites

- **Validated OS:** Ubuntu 26.04.1 LTS (Kernel `7.0.0-56-generic`, PipeWire `1.6.2`, WirePlumber `1.6.2`, GNOME Wayland + XWayland, Secure Boot enabled)
- **Expected Compatibility (unverified on other distros):** Ubuntu 24.04+ and systemd/PipeWire/libinput Linux distributions with `CONFIG_MOUSE_PS2_ALPS=y` and `CONFIG_ACPI_QUICKSTART=m/y`
- **Required system binaries (checked automatically by preflight):**
  - `systemd` (`/run/systemd/system`), `python3`, `install`, `awk`, `pipewire`, `pw-cli`, `pw-dump`, `systemd-hwdb`, `udevadm`, `journalctl`
- **Recommended desktop packages:**
  - `wpctl` (WirePlumber), `libnotify-bin` (`notify-send`), `python3-gi`, `gir1.2-gtk-3.0`, `libinput-tools` (for diagnostics)

---

## 2. Installing All Components

```bash
git clone https://github.com/eun0115/Inspiron-13Z-5323-Linux-Drivers.git
cd Inspiron-13Z-5323-Linux-Drivers
sudo bash install-all.sh
```

Selective installation:

```bash
sudo bash install-all.sh --touchpad   # Project A: Alps Touchpad only
sudo bash install-all.sh --audio      # Project B: CS4213 + MaxxAudio 4 DSP only
sudo bash install-all.sh --buttons    # Project C: Three Dedicated Physical Buttons only
```

Inspect active manifest state at any time:

```bash
bash install-all.sh --status
```

### Post-Install Steps
1. **First-time install:** Reboot once so:
   - `snd-hda-intel` loads `/lib/firmware/dell-5323-cs4213.fw` (`InitVerbs`),
   - GNOME/Mutter reloads `/etc/libinput/local-overrides.quirks`, and
   - `systemd-journal` group membership (used for stock-kernel Button 2 WMI events) activates for your login session.
2. **Re-install / updates:** PipeWire DSP, button daemon, and floating OSD reload live; log out and back in once if touchpad quirks changed.

---

## 3. Centralized Manifest & Idempotent Backups

Every install records system changes in:
- `/var/lib/dell5323-drivers/manifest.json`
- `/var/lib/dell5323-drivers/backups/` (`0700` root-only)

What is preserved on **first install only** (repeated installs are idempotent and never overwrite original backups):
- Pre-existing target files (content, permissions, UID/GID, or symlink target)
- Original GNOME touchpad `gsettings` values (`tap-to-click`, `tap-and-drag`, `two-finger-scrolling-enabled`, `disable-while-typing`, `click-method`, `speed`)
- Registered GNOME custom keybinding slot (`dell5323-button3` / `Launch3`)
- Whether `$SUDO_USER` was already a member of `systemd-journal` prior to installation
- Reference-counted shared files and services (`dell5323-osd` / `dell5323-osd.service` shared by `audio` and `buttons`)

---

## 4. Security Notes

- **`systemd-journal` group membership (Project C):** Added *only* so the unprivileged user button daemon can observe stock-kernel `dell_wmi` `0xe02a` (Button 2) log entries without an out-of-tree kernel module or Secure Boot MOK signing. Note that membership in `systemd-journal` grants read access to system/kernel journal logs. Applying/upstreaming `dedicated-buttons/patches/0001-platform-x86-dell-wmi-inspiron-5323-keys.patch` delivers native `KEY_PROG2` via evdev and removes the need for journal access entirely. On uninstall, `uninstall-all.sh` automatically removes your user from `systemd-journal` if our installer added it.
- **`udev` `uaccess` rule:** Scoped strictly to `Quickstart Button 1`, `Quickstart Button 2`, and `Dell WMI hotkeys`. The main PS/2 keyboard (`AT Translated Set 2 keyboard`) is **never** exposed to userspace.
- **No `shell=True` / no `/tmp` runtime files:** Custom button actions are parsed via `shlex.split` (`shell=False`) and runtime IPC files (FIFO/locks/cache) live strictly inside `$XDG_RUNTIME_DIR` (or private `0700` `~/.cache/dell5323-runtime`).

---

## 5. Audio Preamp Tuning & Optional Limiter

Default MaxxAudio DSP makeup gain is conservative (`+3.0 dB` for `MaxxSense`/`Music`/`Movies`/`Gaming`, `+3.5 dB` for `Voice`, `0.0 dB` for `Off`) to reduce hard digital clipping risk at `0 dBFS`:

```bash
dell5323-audio-mode preamp        # Show current preamp offset (default: 0.00 dB)
dell5323-audio-mode preamp +1.5   # Boost loudness live (clamped safely to [-12.0, +6.0] dB)
dell5323-audio-mode preamp -2.0   # Add extra digital headroom live
dell5323-audio-mode status        # Inspect active mode, preamp, buffer period & PipeWire nodes
```

---

## 6. Safe Complete Rollback

```bash
sudo bash uninstall-all.sh
```

Or roll back a single component:

```bash
sudo bash uninstall-all.sh --touchpad
sudo bash uninstall-all.sh --audio
sudo bash uninstall-all.sh --buttons
```

Rollback automatically restores backed-up pre-existing files with original ownership/permissions, removes newly created files, restores original GNOME touchpad `gsettings`, removes the `dell5323-button3` GNOME shortcut, reverts `systemd-journal` membership if added by the installer, disables systemd user units, and removes `/var/lib/dell5323-drivers/` once all components are uninstalled. Reboot once after full rollback to clear stock kernel `snd-hda-intel` and `atkbd` `force_release` state.
