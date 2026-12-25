# Project C — Three Dedicated Physical Buttons (Dell Inspiron 13z 5323)

## Confirmed 1-to-1 Hardware Mapping (Ubuntu 26.04.1 LTS / Kernel 7.0.0-56)

| Physical Button | Confirmed Linux Hardware Event | Native Linux Restoration |
| :--- | :--- | :--- |
| **Button 1 (Leftmost — Settings)** | Upstream `Quickstart Button 1` (`PNP0C32:00`, `KEY_UNKNOWN=240`) + `dell_wmi` `0xe0f0` | Opens native GTK 3 (or GTK 4 Cairo) **Instant Launch Settings GUI** (`dell5323-button-config`) to remap Button 3 |
| **Button 2 (Middle — MaxxAudio)** | `dell_wmi` `0x0000 / 0xe02a` (press) + `0xe02b` (release) | Live-cycles **MaxxAudio 4 PipeWire DSP** modes (`dell5323-audio-mode cycle`) + floating icon OSD |
| **Button 3 (Rightmost — Instant Launch)** | PS/2 `atkbd serio0` scancode **`0x60`** *(make-only, no hardware release scancode!)* | Mapped to **`!KEY_PROG3`** (`force_release` + `Launch3`) via `udev` `hwdb` → runs configured action (default: **Toggle Mic Mute**) + taskbar-free bottom-center floating icon OSD (`dell5323-osd`) |

## Zero-DKMS, Secure-Boot-Safe Architecture

- **`configs/90-dell5323-buttons.hwdb`** — Maps `atkbd` scancode `0x60` → **`!prog3`**, enabling kernel `force_release` (`96` in `/sys/devices/platform/i8042/serio0/force_release`) so the missing hardware break scancode never causes stuck-key auto-repeat storms.
- **`configs/99-dell5323-buttons-input.rules`** — Grants `uaccess` strictly to `Quickstart Button 1/2` and `Dell WMI hotkeys` (never exposes `AT Translated Set 2 keyboard`).
- **`src/dell5323-buttons-daemon.py`** — Resilient user daemon matching devices by ACPI/WMI sysfs identity + name, reconciling missing devices after suspend/resume, auto-restarting the `journalctl -k` Button 2 watcher on exit, and launching custom actions safely via `shlex.split` (`shell=False`).
- **`src/dell5323-button-config.py`** — Instant Launch remapper UI (prefers GTK 3 first, falls back to GTK 4 with `GSK_RENDERER=cairo` to avoid Ivy Bridge HD 4000 GPU hangs, then `zenity`).
- **`src/dell5323-run-button3`** — Pure-bash hot-path runner bound to GNOME `Launch3` with 200 ms `flock -n` cooldown guard and safe `shlex` custom-command execution (note: shell pipelines like `|`/`&&` require invoking a script file).
- **`src/dell5323-osd.py`** — Resident GTK 3 floating Icon OSD popup (1.5 s auto-hide) using XWayland override-redirect `Gtk.WindowType.POPUP` so Ubuntu Dock/taskbar never shows a flashing icon; falls back cleanly to 1.5 s `CloseNotification` if XWayland is absent.
- **`patches/0001-platform-x86-dell-wmi-inspiron-5323-keys.patch`** — Upstream-ready kernel patch for `drivers/platform/x86/dell/dell-wmi-base.c` (once upstreamed/applied, eliminates `systemd-journal` group membership completely).
- **`legacy-dkms/`** — Archived experimental/legacy C/DKMS fallback for minimal kernels built without `CONFIG_ACPI_QUICKSTART` (unused on Ubuntu).

## Security Note (`systemd-journal`)

On stock Secure-Boot kernels without the `dell-wmi-base.c` patch, `install.sh` adds `$SUDO_USER` to `systemd-journal` so `dell5323-buttons-daemon` can watch `dell_wmi` `0xe02a` events without root privileges. Membership is recorded in `/var/lib/dell5323-drivers/manifest.json` and automatically reverted by `uninstall.sh` if added by our installer.

## Usage

```bash
sudo bash scripts/install.sh     # Or from repo root: sudo bash install-all.sh --buttons
sudo bash scripts/uninstall.sh   # Exact manifest-driven rollback
```
