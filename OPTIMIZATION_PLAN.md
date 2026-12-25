# Optimization Plan — Dell Inspiron 13z 5323 Linux Drivers

- **Target Branch:** `feature/stability-and-optimization` (branched from `main` @ `19f92a4`)
- **Based On:** [`AUDIT_REPORT.md`](AUDIT_REPORT.md)
- **Constraint:** Preserve all verified Dell Inspiron 13z 5323 functionality (Projects A, B, C), keep projects modular, keep zero-DKMS / Secure Boot compatibility, and never claim unexecuted physical hardware validation.

---

## Commit 1 — Priority 1: Centralized Installer Manifest, Backup & Full Rollback (`scripts/lib-dell5323-installer.sh` + All Installers/Uninstallers)

### Files to Create / Modify
- **Create:** `scripts/lib-dell5323-installer.sh`
- **Modify:** `install-all.sh`, `uninstall-all.sh`, `alps-touchpad/scripts/{install,uninstall}.sh`, `maxxaudio/scripts/{install,uninstall}.sh`, `dedicated-buttons/scripts/{install,uninstall}.sh`

### Why Necessary
Resolves **P1-1 through P1-7** (`CRITICAL` / `HIGH`):
- Guarantees **exact original-state preservation** in `/var/lib/dell5323-drivers/manifest.json` + `/var/lib/dell5323-drivers/backups/` (first-time-only backups so repeated installs are 100% idempotent and never create `.bak.*` clutter).
- Tracks original file existence, mode (`stat -c '%a'`), owner/group (`stat -c '%u:%g'`), managed file blocks (`local-overrides.quirks`), GNOME `gsettings` keys (original values), GNOME custom keybinding (`dell5323-button3`), `systemd-journal` prior membership, and systemd user services per component (`touchpad`, `audio`, `buttons`, `osd`).
- Reference-counts the shared floating OSD (`dell5323-osd`) across `audio` and `buttons` so removing one component does not break the other, while removing both cleans up `dell5323-osd` completely.
- Adds preflight checks (root check, systemd check, Dell 5323 DMI guard, required/optional binary verification, conflicting `/etc/modprobe.d/*` `snd-hda-intel` notice) and clean partial-failure traps.

### Expected Behavior & Rollback
- Running `sudo bash install-all.sh` twice produces zero duplicate backups, zero duplicate GNOME keybindings, and identical system state.
- Running `sudo bash uninstall-all.sh` (or any component `uninstall.sh`) restores backed-up pre-existing files with original owner/mode, deletes newly installed files, restores saved GNOME touchpad `gsettings`, removes the `dell5323-button3` GNOME shortcut, removes `$SUDO_USER` from `systemd-journal` *only if our installer added them*, disables user services, reloads udev/hwdb, and removes the manifest once all components are uninstalled.

### Potential Regressions & Mitigation
- **Risk:** JSON manifest manipulation in shell could break on unusual characters.
- **Mitigation:** Implement all manifest read/write operations inside `scripts/lib-dell5323-installer.sh` via safe Python 3 helper functions (`json` + `os.replace` atomic writes), passing arguments via `sys.argv` (zero shell interpolation!). Unit-test install → re-install → partial uninstall → full rollback against a sandboxed root/home temp tree in `tests/run-audit-tests.py`.

---

## Commit 2 — Priority 2 & 3: PipeWire Client Hardening, Safe Gain Staging & Configurable Preamp (Project B)

### Files to Modify / Reorganize
- **Modify:** `maxxaudio/configs/pipewire/dell5323-maxxaudio.conf`
- **Modify:** `maxxaudio/configs/dell5323-maxxaudio.service`
- **Modify:** `maxxaudio/src/dell5323-audio-mode`
- **Move (git mv):** `maxxaudio/configs/pipewire/{maxxsense,music,movies,voice,gaming}.conf` → `maxxaudio/legacy/static-presets/` and `maxxaudio/src/dell5323-maxxaudio-tray.py` + `maxxaudio/configs/dell5323-maxxaudio-tray.service` → `maxxaudio/optional/tray/` with concise READMEs.

### Why Necessary
Resolves **P2-2 through P2-6** and **P3-1 through P3-3**:
- Explicitly sets `core.daemon = false` and `core.name = "dell5323-maxxaudio-client"` in `dell5323-maxxaudio.conf` (confirming client-only integration with desktop `pipewire-0`).
- Upgrades `dell5323-maxxaudio.service` to `BindsTo=pipewire.service` + `ExecStartPre=/bin/rm -f %t/dell5323-maxxaudio.ctrl_id` (invalidates stale cached PipeWire node IDs on restart) + safe non-blocking `ExecStartPost=-/usr/local/bin/dell5323-audio-mode restore` (deadlock-free `allow_start=0` with `timeout 3` so saved user mode survives PipeWire restarts and reboots!).
- Eliminates `eval "$info"` in `dell5323-audio-mode` (replaced with safe `while IFS='=' read -r k v` parsing).
- Replaces `/tmp` fallback with private `0700` user runtime directory (`${XDG_RUNTIME_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/dell5323-runtime}`).
- Implements **conservative default gain staging + configurable DSP preamp** (`dell5323-audio-mode preamp [dB]`, stored in `~/.config/dell5323-maxxaudio/preamp_db`, clamped safely to `[-12.0, +6.0]` dB):
  - Reduces worst-case stacked peak gain (`music` `bass` `+3.5` instead of `+4.5`, default makeup `+3.0 dB` for `maxxsense`/`music`/`movies`/`gaming`, `+3.5 dB` for `voice`, `0.0 dB` for `off`), cutting hard-clipping risk at `0 dBFS` while allowing the user to dial preamp up/down cleanly with `dell5323-audio-mode preamp +1.5` (applied live without stopping playback!).
  - Adds optional bass toggle or clear documentation of optional PipeWire LADSPA/LV2 true-peak limiter (`swh-plugins` / `lsp-plugins`).
- Documents exact latency distinction: `1024/48000` = **21.33 ms** configured DSP buffer period (end-to-end audio latency is higher); `~5 ms` refers solely to CLI parameter-switch execution time.

### Potential Regressions & Mitigation
- **Risk:** Default loudness is ~1.5 dB lower than `+4.5 dB` to protect against `0 dBFS` clipping on loud tracks.
- **Mitigation:** One-command instant live adjustment (`dell5323-audio-mode preamp +1.5`) restores prior gain permanently if desired, and preserves zero-interruption live switching.

---

## Commit 3 — Priority 4 & 6: Dedicated Button Daemon Resilience, Security Hardening & Legacy DKMS Quarantine (Project C)

### Files to Modify / Reorganize
- **Modify:** `dedicated-buttons/src/dell5323-buttons-daemon.py`
- **Modify:** `dedicated-buttons/src/dell5323-run-button3`
- **Modify:** `dedicated-buttons/src/dell5323-osd.py`
- **Modify:** `dedicated-buttons/src/dell5323-button-config.py`
- **Move (git mv):** `dedicated-buttons/src/{dell5323_buttons.c,Makefile,dkms.conf}` → `dedicated-buttons/legacy-dkms/` with a clear `legacy-dkms/README.md`.

### Why Necessary
Resolves **P4-1 through P4-6** and **P6-1**:
- **Device discovery & suspend/resume recovery:** `dell5323-buttons-daemon.py` matches devices by canonical `realpath` + ACPI/WMI sysfs path (`PNP0C32`, `PNP0C14`, `quickstart/`) with device-name fallback, periodically reconciles **any** missing device (not only when `fds` is empty!), and automatically restarts the `journalctl -k` Button 2 watcher with exponential backoff if it exits.
- **Security hardening:**
  - Replaces `subprocess.Popen(action_spec, shell=True)` with `shlex.split()` + `shell=False` in `dell5323-buttons-daemon.py`.
  - Replaces unsafe `bash -c "$action"` in `dell5323-run-button3` with safe argument-vector execution (`exec` via parsed array, rejecting empty/control-char strings).
  - Eliminates world-writable `/tmp` fallback across `dell5323-run-button3`, `dell5323-osd.py`, and `dell5323-button-config.py` (uses `$XDG_RUNTIME_DIR` or private `0700` `~/.cache/dell5323-runtime`).
  - Adds structured Python `logging` + config validation.
- **Legacy DKMS clarity:** Moves unused `dell5323_buttons.c` / `Makefile` / `dkms.conf` to `dedicated-buttons/legacy-dkms/` so the primary Secure-Boot-safe zero-DKMS architecture is unambiguous.

### Potential Regressions & Mitigation
- **Risk:** `shlex.split()` does not interpret shell pipes/redirects (`|`, `>`, `&&`) if a user manually puts a complex shell pipeline in Button 3 custom command.
- **Mitigation:** Standard commands with arguments (`xdg-open https://...`, `firefox --new-window ...`, `/path/to/script.sh arg1`) work natively without a shell; users needing shell pipelines can invoke a script file cleanly. Document this clearly in `dedicated-buttons/README.md`.

---

## Commit 4 — Priority 5 & 7: Touchpad Polish, Automated Test Suite & Complete Documentation

### Files to Create / Modify
- **Create:** `tests/run-audit-tests.py` (static + unit test suite: Python AST/compile check, bash structural & anti-pattern linter, systemd unit verification, PipeWire HOCON syntax & gain-budget validation, hwdb/udev/libinput quirks checks, and live temp-dir manifest install/reinstall/rollback tests)
- **Create:** `INSTALLATION.md`, `CHANGELOG.md`, `OPTIMIZATION_REPORT.md`
- **Modify:** `README.md`, `DEVELOPMENT.md`, `TESTING.md`, `alps-touchpad/README.md`, `maxxaudio/README.md`, `dedicated-buttons/README.md`

### Testing & Verification Plan (Phase 4)
1. Run `tests/run-audit-tests.py` on the ASUS FX506HC workstation (all static checks, Python compile, config/unit checks, and sandboxed manifest backup/rollback integration tests).
2. Run `bash -n` on every `.sh` and bash CLI script (if accessible via Git Bash) and `py_compile` on every `.py` script.
3. Explicitly list every check **verified statically/automatically on ASUS FX506HC** vs. **requiring physical re-validation on the Dell Inspiron 13z 5323** (no fabricated hardware validation claims).

### Rollback Strategy
- All changes live strictly on `feature/stability-and-optimization`; `main` remains untouched at `19f92a4` until owner review and approval.
- Every commit is atomic and individually revertible (`git revert <sha>`).
