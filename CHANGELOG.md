# Changelog — Dell Inspiron 13z 5323 Linux Drivers

All notable changes are documented here.

## [v0.1.0] — Stabilization & Security Hardening (2026-12-25)

Physically verified on the target Dell Inspiron 13z 5323 (`Ubuntu 26.04.1 LTS`, Kernel `7.0.0-56-generic`, PipeWire `1.6.2`, Secure Boot enabled) and backed by 197/197 passing automated checks.

### Added
- **Centralized Installation Manifest & Rollback Engine:** `scripts/manifest_helper.py` and `scripts/lib-dell5323-installer.sh` storing atomic JSON state in `/var/lib/dell5323-drivers/manifest.json` and `0700` pre-install backups in `/var/lib/dell5323-drivers/backups/`.
- **Configurable Live DSP Preamp:** `dell5323-audio-mode preamp [dB]` (clamped to `[-12.0, +6.0] dB`, stored in `~/.config/dell5323-maxxaudio/preamp_db`, applied live without stopping playback).
- **Automated Verification Suite:** `tests/run-audit-tests.py` covering LF line endings, Python AST/security checks, Bash `bash -n` & static security checks, systemd unit validation, PipeWire client/gain-budget checks, hardware scoping checks, and sandboxed manifest backup/rollback integration tests (197/197 passing).
- **Audit & Operations Documentation:** `AUDIT_REPORT.md`, `OPTIMIZATION_PLAN.md`, `INSTALLATION.md`, `CHANGELOG.md`, `OPTIMIZATION_REPORT.md`.

### Changed
- **Installers & Uninstallers (`install-all.sh`, `uninstall-all.sh`, all 3 component scripts):**
  - Replaced ad-hoc `.bak.*` file clutter and partial uninstallers with idempotent, manifest-backed installs and exact rollback of files, original permissions/ownership, GNOME touchpad `gsettings`, GNOME `dell5323-button3` custom keybinding, `systemd-journal` group membership (only when added by installer), and reference-counted shared OSD service (`dell5323-osd.service`).
  - Added preflight platform (`systemd`), hardware DMI guard, dependency checks, and `/etc/modprobe.d/` `snd-hda-intel` conflict notice.
- **Project B (PipeWire Audio & Gain Staging):**
  - Declared explicit `core.daemon = false` and `core.name = "dell5323-maxxaudio-client"` in `dell5323-maxxaudio.conf`.
  - Hardened `dell5323-maxxaudio.service` with `BindsTo=pipewire.service`, stale `ctrl_id` cache invalidation (`ExecStartPre`), and bounded mode restoration (`ExecStartPost` with `timeout 3`).
  - Lowered default makeup gain from `+4.5/+5.5 dB` to conservative `+3.0/+3.5 dB` (and trimmed `music` bass shelf to `+3.5 dB`) to reduce `0 dBFS` digital clipping risk; users can adjust live via `dell5323-audio-mode preamp`.
  - Eliminated `eval` in `dell5323-audio-mode` (`parse_discovered_nodes`) and removed `/tmp` fallbacks.
  - Corrected latency documentation (`1024/48000` = `21.33 ms` DSP period vs. CLI switch execution time) and clearly distinguished sub-bass HPF attenuation from full physical speaker protection.
  - Archived legacy static presets under `maxxaudio/legacy/static-presets/` and optional top-bar tray under `maxxaudio/optional/tray/`.
- **Project C (Dedicated Physical Buttons):**
  - Upgraded `dell5323-buttons-daemon.py` with sysfs ACPI/WMI + name device classification, periodic missing-device reconciliation (suspend/resume recovery), auto-restarting `journalctl -k` Button 2 watcher with backoff, duplicate Button 1 GUI prevention, and structured logging.
  - Removed `shell=True` (`dell5323-buttons-daemon.py`), removed `bash -c` (`dell5323-run-button3`), and eliminated `/tmp` fallbacks across all Project C scripts.
  - Moved unused legacy C/DKMS fallback (`dell5323_buttons.c`, `Makefile`, `dkms.conf`) to `dedicated-buttons/legacy-dkms/`.

---

## [Baseline] — `main` (`19f92a4`, 2026-12-25)

- Phase 0 Windows reconnaissance toolkit (`windows-tools/`) executed on physical Dell Inspiron 13z 5323 (`Inspiron-13Z-5323-Hardware-Dump_20261225-085111`).
- Ubuntu 26.04.1 LTS baseline probe (`diagnostics/dell5323-linux-baseline-20261225-101232.txt`) captured.
- Project A (`alps-touchpad`), Project B (`maxxaudio`), and Project C (`dedicated-buttons`) implemented, physically validated on the Dell Inspiron 13z 5323, and merged into `main` with unified `install-all.sh` / `uninstall-all.sh`.
