# Project C — Three Dedicated Physical Buttons (Dell Inspiron 13z 5323)

## Confirmed 1-to-1 Hardware Mapping (Verified on Ubuntu 26.04 LTS / Kernel 7.0.0-56)

| Physical Button | Confirmed Linux Hardware Event | Native Linux Restoration |
| :--- | :--- | :--- |
| **Button 1 (Leftmost — Settings)** | Upstream `Quickstart Button 1` (`PNP0C32:00`, `KEY_UNKNOWN=240`) + `dell_wmi` `0xe0f0` | Opens native GTK 3 **Instant Launch Settings GUI** (`dell5323-button-config`) to remap Button 3 |
| **Button 2 (Middle — MaxxAudio)** | `dell_wmi` `0x0000 / 0xe02a` (press) + `0xe02b` (release) | Cycles **MaxxAudio 4 PipeWire DSP** modes (`dell5323-audio-mode cycle`) + desktop OSD |
| **Button 3 (Rightmost — Instant Launch)** | PS/2 `atkbd serio0` scancode **`0x60`** (`isa0060/serio0`) | Mapped to `KEY_PROG3` (`Launch3`) via `udev` `hwdb` → runs user-configured action (default: **Toggle Mic Mute** + OSD) |

## Zero-DKMS, Secure-Boot-Safe Architecture

Because Ubuntu's stock kernel already loads upstream `quickstart` for `PNP0C32` and `atkbd` supports native `hwdb` remapping for scancode `0x60`, **no out-of-tree kernel module is required!**

- **`configs/90-dell5323-buttons.hwdb`** — Remaps PS/2 scancode `0x60` → `KEY_PROG3` (`Launch3`).
- **`configs/99-dell5323-buttons-input.rules`** — Grants `uaccess` strictly to `Quickstart Button 1/2` and `Dell WMI hotkeys` (never exposes the main keyboard).
- **`src/dell5323-buttons-daemon.py`** — Handles Button 1 (`Quickstart Button 1`) and Button 2 (`dell_wmi` `0xe02a` via kernel journal or native `KEY_PROG2` when patched).
- **`src/dell5323-button-config.py`** — Native GTK 3 Instant Launch GUI (with `zenity` fallback) opened by Button 1 to configure Button 3.
- **`src/dell5323-run-button3`** — Executes Button 3's configured action from `~/.config/dell5323-buttons.conf` (bound to GNOME `Launch3` shortcut automatically by `install.sh`).
- **`patches/0001-platform-x86-dell-wmi-inspiron-5323-keys.patch`** — Upstream-ready kernel patch for `drivers/platform/x86/dell/dell-wmi-base.c` adding `0xe02a -> KEY_PROG2` and `KE_IGNORE` for `0xe02b`/`0xe0f0`.
- *(Note: `src/dell5323_buttons.c` is retained in `src/` only as a fallback for minimal distros built without `CONFIG_ACPI_QUICKSTART`.)*

## Installation & Rollback on Ubuntu (Dell Inspiron 13z 5323)

```bash
sudo apt update && sudo apt install -y libnotify-bin
sudo bash scripts/install.sh
```
Log out and log back in once so `systemd-journal` group membership takes effect, then test all three buttons!

### Safe Rollback
```bash
sudo bash scripts/uninstall.sh
```
