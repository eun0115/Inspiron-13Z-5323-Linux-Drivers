# Final Optimization Report — Dell Inspiron 13z 5323 Linux Drivers

- **Branch:** `feature/stability-and-optimization` (branched from `main` @ `19f92a4`; not merged or pushed pending owner review)
- **Development / Audit Workstation:** ASUS TUF Gaming F15 FX506HC (static analysis, unit/integration testing, documentation only — zero Dell configs applied)
- **Target Hardware:** Dell Inspiron 13z 5323 (`0J4MPR A00`, BIOS `A18`, Core i3-3217U, Intel HD Graphics 4000, Subsystem `1028:055B`)

---

## 1. Executive Summary

All 7 audit priorities from [`AUDIT_REPORT.md`](AUDIT_REPORT.md) and [`OPTIMIZATION_PLAN.md`](OPTIMIZATION_PLAN.md) were implemented on `feature/stability-and-optimization` in clean, modular commits without breaking or rewriting any working hardware subsystem:

1. **Priority 1 — Centralized Manifest, Idempotent Backups & Complete Rollback (`bad1691`):**
   - Created `scripts/manifest_helper.py` and `scripts/lib-dell5323-installer.sh` managing `/var/lib/dell5323-drivers/manifest.json` + `0700` original-file backups.
   - Closed all rollback gaps: GNOME `dell5323-button3` custom keybinding removal, GNOME touchpad `gsettings` restoration, conditional `systemd-journal` group removal (only when added by our installer), original file ownership/permission restoration, and reference-counted shared `dell5323-osd` lifecycle.
   - Eliminated `/etc/libinput/local-overrides.quirks.bak.*` backup clutter on repeated installs.
2. **Priority 2 & 3 — PipeWire Client Hardening, Safe Gain Staging & Live Preamp (`3cd2a96`):**
   - Confirmed `pipewire -c dell5323-maxxaudio.conf` is an upstream-supported PipeWire **client** connecting to desktop `pipewire-0` (not a competing server); added explicit `core.daemon = false`, `BindsTo=pipewire.service`, stale `ctrl_id` cache invalidation, and bounded `restore` after restarts.
   - Replaced `eval` in `dell5323-audio-mode` with safe key/value parsing and replaced `/tmp` fallbacks with private `0700` per-user runtime dirs.
   - Lowered default makeup gain (`+3.0/+3.5 dB`) and `music` bass shelf (`+3.5 dB`) to reduce `0 dBFS` digital clipping risk, and added live configurable `dell5323-audio-mode preamp [dB]` (`[-12.0, +6.0] dB`).
   - Corrected latency documentation (`1024/48000` = `21.33 ms` configured DSP buffer period vs. CLI switch execution time) and clearly distinguished sub-bass HPF attenuation from physical speaker thermal/excursion protection.
   - Archived legacy static presets (`maxxaudio/legacy/static-presets/`) and optional top-bar tray (`maxxaudio/optional/tray/`).
3. **Priority 4 & 6 — Button Daemon Resilience, Security Hardening & Legacy DKMS Quarantine (`a85df86`):**
   - Upgraded `dell5323-buttons-daemon.py` with sysfs ACPI/WMI + name classification, periodic missing-device reconciliation (suspend/resume recovery), auto-restarting `journalctl -k` Button 2 watcher with backoff, and structured logging.
   - Eliminated `shell=True`, `bash -c`, and `/tmp` fallbacks across all Project C scripts.
   - Moved unused legacy C/DKMS fallback files to `dedicated-buttons/legacy-dkms/` with explicit documentation.
4. **Priority 5 & 7 — Automated Verification & Documentation (`1694ddb` + docs commit):**
   - Built `tests/run-audit-tests.py` (**197/197 passing** on ASUS workstation, including GNU `bash -n`, Python 3.15 AST/security scans, systemd/PipeWire/hardware scoping checks, and live sandboxed manifest backup/rollback integration tests).
   - Created `INSTALLATION.md`, `CHANGELOG.md`, `OPTIMIZATION_REPORT.md` and synchronized `README.md`, `DEVELOPMENT.md`, `TESTING.md`, and all 3 subproject READMEs.

---

## 2. Verification Results (ASUS FX506HC Workstation)

### Commands Executed
```powershell
py -3 -u tests/run-audit-tests.py
```

### Results
- **Passed:** `197 / 197`
- **Failed:** `0`
- **Checks Verified Automatically:**
  - Unix LF line endings across all 31 active Linux scripts, units, and configs
  - Python 3.15 AST syntax validity + zero `shell=True`, zero `eval()`, zero `/tmp` fallbacks across all 5 active `.py` files
  - GNU `bash -n` syntax validation (`C:\Program Files\Git\bin\bash.exe`) + `set -euo pipefail` + zero `eval` + zero `bash -c` + zero `/tmp` fallbacks across all 15 active bash scripts
  - Systemd unit INI structure, absolute `ExecStart`, `BindsTo=pipewire.service`, and `ctrl_id` cache invalidation
  - PipeWire `core.daemon = false`, `1024/48000` latency, CS4213 sink pinning, all 11 biquad nodes, conservative default gain budget, and `Off` bypass unity
  - DMI hardware scoping (`Inspiron*5323*`), `!prog3` `force_release`, scoped `uaccess` (never exposing `AT Translated Set 2 keyboard`), and exact CS4213 codec ID (`0x10134213 0x1028055b`)
  - Sandboxed end-to-end `manifest_helper.py` install → idempotent re-install → partial rollback (shared OSD preserved) → full rollback (original file restored verbatim, new files deleted, gsettings/keybinding/group plans verified, manifest cleaned up)

### Tools Not Available Locally on Windows Workstation
- `shellcheck` (not installed on Windows workstation; recommended to run on Ubuntu/CI: `shellcheck install-all.sh uninstall-all.sh scripts/*.sh */scripts/*.sh`)
- `systemd-analyze verify` (Linux-only; run on Dell Ubuntu after install)

---

## 3. Unverified Functionality Requiring Physical Dell Inspiron 13z 5323 Validation

Because all changes on `feature/stability-and-optimization` were developed and statically verified on the ASUS FX506HC workstation, the following items are **NOT yet physically validated** until tested on the Dell Inspiron 13z 5323:

1. **Full Install → Re-install → Partial Uninstall → Full Rollback** on live Ubuntu 26.04.1 LTS (including verifying GNOME `dell5323-button3` shortcut removal, touchpad `gsettings` restoration, and `systemd-journal` group restoration).
2. **`dell5323-maxxaudio.service` `BindsTo=pipewire.service` + `ExecStartPost` `restore`** behavior across `systemctl --user restart pipewire.service` and cold reboot.
3. **Conservative default makeup gain (`+3.0 / +3.5 dB`) & live `dell5323-audio-mode preamp`** subjective loudness and clipping check on real CS4213 speakers and headphones (peak levels, CPU utilization, and absence of artifacts).
4. **Suspend/resume recovery** of `dell5323-buttons-daemon.py` (Button 1 `Quickstart Button 1` + Button 2 `journalctl -k` watcher) and Alps touchpad (`ALPS_PROTO_V5`).
5. **Custom button command launch** via `shlex.split` (`shell=False`) in `dell5323-run-button3` and `dell5323-buttons-daemon.py`.

---

## 4. Remaining Risks & Open Items

- **`systemd-journal` group trade-off:** Still required on stock Secure-Boot kernels to observe `dell_wmi 0xe02a` (Button 2). Submitting `dedicated-buttons/patches/0001-platform-x86-dell-wmi-inspiron-5323-keys.patch` upstream to the Linux kernel is the long-term solution to eliminate journal access completely.
- **No built-in digital true-peak limiter in stock PipeWire:** PipeWire's built-in filter-graph nodes do not include a lookahead true-peak limiter without external LADSPA/LV2 packages (`swh-plugins` / `lsp-plugins`). Conservative gain staging + `preamp` clamping mitigates clipping without adding mandatory external plugin dependencies.
- **XWayland dependency for taskbar-free floating OSD:** `dell5323-osd.py` relies on XWayland override-redirect `Gtk.WindowType.POPUP` on GNOME Wayland (gracefully falls back to 1.5 s `CloseNotification` if XWayland is disabled).
- **Untracked files preserved in working tree:** `Inspiron-13Z-5323-Linux-Drivers.txt` and root duplicate `dell5323-linux-baseline-20261225-101232.txt` were preserved untouched per instructions.
