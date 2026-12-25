# Engineering Audit Report — Dell Inspiron 13z 5323 Linux Drivers

- **Audit Baseline Commit:** `19f92a4` (`main`)
- **Audit Branch:** `feature/stability-and-optimization`
- **Audit Workstation:** ASUS TUF Gaming F15 FX506HC (static code/architecture audit only; zero Dell configurations applied)
- **Target Hardware:** Dell Inspiron 13z 5323 (`0J4MPR A00`, BIOS `A18`, Intel Core i3-3217U, Intel HD Graphics 4000, Subsystem `1028:055B`)
- **Validated Target Environment:** Ubuntu 26.04.1 LTS, Kernel `7.0.0-56-generic`, PipeWire `1.6.2`, WirePlumber `1.6.2`, GNOME Wayland + XWayland (Secure Boot enabled)

> **Evidence Classification Key:**
> - **[CONFIRMED]** — Directly verified from repository source code, captured Windows dumps, or live Dell Linux diagnostic logs.
> - **[STRONGLY SUPPORTED]** — Supported by upstream Linux/PipeWire/systemd documentation and code inspection, pending physical re-validation on the Dell 5323.
> - **[INFERENCE]** — Engineering deduction from system behavior without direct instrumentation on the Dell 5323.
> - **[UNVERIFIED]** — Cannot be measured from the ASUS workstation without physical testing on the Dell 5323.

---

## 1. Existing Architecture Overview

The repository contains three modular hardware restoration subprojects plus Phase 0 Windows reconnaissance tools and a unified installer (`install-all.sh` / `uninstall-all.sh`):

| Subproject | Directory | Current Runtime Architecture | Prior Physical Validation on Dell 5323 |
| :--- | :--- | :--- | :--- |
| **Project A — Alps Touchpad** | `alps-touchpad/` | Upstream `psmouse` (`ALPS_PROTO_V5` Dolphin) + DMI-scoped `/etc/libinput/local-overrides.quirks` (`79x42`, `8:5` pressure/tap, `120` palm, internal PS/2 DWT) + Xorg fallback + GNOME `gsettings` | **[CONFIRMED]** Reported working on par with Windows |
| **Project B — CS4213 + MaxxAudio 4** | `maxxaudio/` | ALSA `snd-hda-intel` early-patch firmware (`/lib/firmware/dell-5323-cs4213.fw` + `/etc/modprobe.d/dell-5323-cs4213.conf`) + persistent 11-node PipeWire `filter-chain` client (`dell5323-maxxaudio.service`) + live `pw-cli set-param` switcher (`dell5323-audio-mode`) | **[CONFIRMED]** Reported working cleanly with live switching |
| **Project C — Dedicated Buttons** | `dedicated-buttons/` | Zero-DKMS, Secure-Boot-safe: `udev` hwdb (`KEYBOARD_KEY_60=!prog3` `force_release`) + scoped `uaccess` rule + `dell5323-buttons-daemon.py` (`Quickstart Button 1` + `journalctl -k` `dell_wmi 0xe02a`) + GTK3/4 mapper (`dell5323-button-config.py`) + GNOME `Launch3` runner (`dell5323-run-button3`) + XWayland override-redirect floating OSD (`dell5323-osd.py`) | **[CONFIRMED]** Reported working cleanly across all 3 buttons + floating OSD |

---

## 2. Detailed Findings by Priority

### Priority 1 — Installer, Backup, Manifest & Rollback Reliability

| ID | Severity | Finding | Evidence & Affected Files |
| :---: | :---: | :--- | :--- |
| **P1-1** | **CRITICAL** | **Incomplete rollback of GNOME custom keybinding (`dell5323-button3`)** — `install.sh` registers `/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dell5323-button3/` (`Launch3`), but `uninstall.sh` never removes the slot or resets its schema keys, leaving a broken shortcut pointing to a deleted binary. | **[CONFIRMED]** `dedicated-buttons/scripts/install.sh` (L59-L83), `dedicated-buttons/scripts/uninstall.sh` |
| **P1-2** | **CRITICAL** | **Incomplete rollback of `systemd-journal` group membership** — `install.sh` unconditionally adds `$SUDO_USER` to `systemd-journal` without recording prior membership, and `uninstall.sh` never reverts it. | **[CONFIRMED]** `dedicated-buttons/scripts/install.sh` (L43-L45), `dedicated-buttons/scripts/uninstall.sh` |
| **P1-3** | **HIGH** | **No centralized installation manifest or original-file backup/restore** — Installers overwrite `/etc/X11/xorg.conf.d/99-dell5323-touchpad.conf`, `/lib/firmware/dell-5323-cs4213.fw`, `/etc/modprobe.d/dell-5323-cs4213.conf`, `/etc/systemd/user/*.service`, `/usr/local/bin/*`, and `/etc/udev/*` without recording prior existence, ownership, or permissions. | **[CONFIRMED]** `install-all.sh`, `alps-touchpad/scripts/install.sh`, `maxxaudio/scripts/install.sh`, `dedicated-buttons/scripts/install.sh` |
| **P1-4** | **HIGH** | **Non-idempotent backup clutter in `/etc/libinput/`** — `alps-touchpad/scripts/install.sh` creates a new timestamped `/etc/libinput/local-overrides.quirks.bak.YYYYMMDD-HHMMSS` file on every reinstall and `uninstall.sh` never removes or restores them. | **[CONFIRMED]** `alps-touchpad/scripts/install.sh` (L34), `alps-touchpad/scripts/uninstall.sh` |
| **P1-5** | **HIGH** | **Unreversed GNOME touchpad `gsettings` changes** — `alps-touchpad/scripts/install.sh` modifies 6 `org.gnome.desktop.peripherals.touchpad` keys without saving previous user values; `uninstall.sh` leaves all 6 modified. | **[CONFIRMED]** `alps-touchpad/scripts/install.sh` (L68-L73), `alps-touchpad/scripts/uninstall.sh` |
| **P1-6** | **MEDIUM** | **Orphaned shared OSD & user state on partial uninstall** — `maxxaudio/scripts/install.sh` can install `/usr/local/bin/dell5323-osd` and `dell5323-osd.service`, but `maxxaudio/scripts/uninstall.sh` never cleans them up if Project C is not installed; user config dirs (`~/.config/dell5323-*`) are undocumented on uninstall. | **[CONFIRMED]** `maxxaudio/scripts/install.sh` (L43-L46), `maxxaudio/scripts/uninstall.sh` |
| **P1-7** | **MEDIUM** | **Missing preflight dependency & init-system checks** — Installers do not verify `systemd`, `python3`, `wpctl`, `pw-cli`, `pw-dump`, `systemd-hwdb`, `udevadm`, or `flock` upfront, nor warn about conflicting `/etc/modprobe.d/` `snd-hda-intel` options. | **[CONFIRMED]** `install-all.sh`, all 3 `scripts/install.sh` |

---

### Priority 2 — PipeWire Audio Architecture

| ID | Severity | Finding | Evidence & Affected Files |
| :---: | :---: | :--- | :--- |
| **P2-1** | **INFO / CONFIRMED** | **Does `pipewire -c dell5323-maxxaudio.conf` spawn a competing PipeWire daemon? NO.** — By upstream PipeWire design (`docs.pipewire.org`, `pipewire -c filter-chain.conf`), `core.daemon` defaults to `false`. Loading `libpipewire-module-protocol-native` + `libpipewire-module-filter-chain` runs as a standard PipeWire **client** connecting to the existing desktop `pipewire-0` daemon, not a second server. | **[CONFIRMED]** `maxxaudio/configs/pipewire/dell5323-maxxaudio.conf`, `maxxaudio/configs/dell5323-maxxaudio.service` |
| **P2-2** | **MEDIUM** | **Implicit client mode & weak service binding to `pipewire.service`** — `dell5323-maxxaudio.conf` does not declare `core.daemon = false` explicitly; `dell5323-maxxaudio.service` uses `Wants=pipewire.service` instead of `BindsTo=pipewire.service` and does not clear stale cached node IDs on restart (`%t/dell5323-maxxaudio.ctrl_id`). | **[CONFIRMED]** `maxxaudio/configs/pipewire/dell5323-maxxaudio.conf`, `maxxaudio/configs/dell5323-maxxaudio.service` |
| **P2-3** | **MEDIUM** | **Saved DSP mode is not restored after PipeWire restart or login** — After removing `ExecStartPost`, restarting `pipewire.service` or rebooting always starts in `MaxxSense` even if the user had selected `Music`, `Voice`, or `Off (Bypass)`. | **[CONFIRMED]** `maxxaudio/configs/dell5323-maxxaudio.service` |
| **P2-4** | **HIGH (SECURITY/RELIABILITY)** | **Unsafe `eval "$info"` in `dell5323-audio-mode`** — `cold_init_and_apply()` runs `eval "$info"` on key-value output emitted by `discover_nodes()`, including PipeWire's `DEFAULT_SINK` string. Any shell metacharacter in a PipeWire sink name would be executed by bash. | **[CONFIRMED]** `maxxaudio/src/dell5323-audio-mode` (L156, L167) |
| **P2-5** | **MEDIUM** | **Stale cached PipeWire node ID risk across restarts** — If PipeWire restarts and reassigns the old numeric `CTRL_ID` to an unrelated node before `$CACHE_FILE` is cleared, `pw-cli set-param` targets the wrong node ID. | **[STRONGLY SUPPORTED]** `maxxaudio/src/dell5323-audio-mode` (L197-L203) |
| **P2-6** | **LOW-MEDIUM** | **Unused legacy PipeWire & tray files still installed/tracked without clear labeling** — `maxxaudio/configs/pipewire/{maxxsense,music,movies,voice,gaming}.conf` (still containing `Freq = 10.0` and no `node.latency`) are still copied into `/usr/share/dell5323-maxxaudio/pipewire/`; `dell5323-maxxaudio-tray.py` & `.service` are superseded by `dell5323-osd`. | **[CONFIRMED]** `maxxaudio/scripts/install.sh` (L40), `maxxaudio/configs/pipewire/*.conf`, `maxxaudio/src/dell5323-maxxaudio-tray.py` |

---

### Priority 3 — Audio Gain Staging, Limiting & Speaker Protection

| ID | Severity | Finding | Evidence & Affected Files |
| :---: | :---: | :--- | :--- |
| **P3-1** | **HIGH** | **Digital clipping risk on hot (`0 dBFS`) tracks due to stacked positive gains with no limiter** — In `music` mode, `bass` (`+4.5 dB` @ 230 Hz) + `gain` (`+4.5 dB` flat) = **`+9.0 dB`** peak digital boost before unity (`1.0`) ALSA output; `voice` reaches **`+7.5 dB`** at 3.2 kHz (`+2.0` + `+5.5`); `gaming` reaches **`+7.5 dB`** above 10.6 kHz (`+3.0` + `+4.5`). Without a digital limiter, full-scale audio will hard-clip at `0 dBFS`. | **[CONFIRMED]** `maxxaudio/configs/pipewire/dell5323-maxxaudio.conf`, `maxxaudio/src/dell5323-audio-mode` (L42-L67) |
| **P3-2** | **MEDIUM** | **Hardcoded non-configurable DSP preamp** — Users cannot reduce or adjust makeup gain (`preamp`) to match listening preferences or headphone vs. speaker headroom without editing installed scripts. | **[CONFIRMED]** `maxxaudio/src/dell5323-audio-mode` |
| **P3-3** | **MEDIUM** | **Documentation conflates CLI switch time (`~5 ms`) with DSP period latency (`1024/48000` ≈ `21.33 ms`) and overstates HPF as "speaker protection"** — A `1024`-frame buffer at `48 kHz` equals `21.33 ms` period duration (end-to-end latency is higher). Likewise, a `224–301 Hz` `bq_highpass` reduces sub-bass excursion energy (matching `5B_MA4.mps`) but is **not** a full physical thermal/excursion speaker protection system. | **[CONFIRMED]** `DEVELOPMENT.md` (L25-L26), `maxxaudio/configs/pipewire/dell5323-maxxaudio.conf` (L29), `maxxaudio/README.md` |

---

### Priority 4 — Dedicated Button Reliability & Security

| ID | Severity | Finding | Evidence & Affected Files |
| :---: | :---: | :--- | :--- |
| **P4-1** | **HIGH** | **Single-device loss never recovers & `journalctl` thread never restarts** — In `dell5323-buttons-daemon.py`, `discover_event_devices()` is only re-run when `fds` is **completely empty** (`if not fds`). If one device disconnects/rebinds (e.g., suspend/resume), it is never re-opened while another device remains open. Similarly, if `journalctl -k -n 0 -f` exits, the Button 2 watcher thread dies permanently. | **[CONFIRMED]** `dedicated-buttons/src/dell5323-buttons-daemon.py` (L190-L220, L246-L260) |
| **P4-2** | **MEDIUM** | **Fragile name-only input device matching** — `discover_event_devices()` checks only exact `sysfs` `device/name` strings without also verifying ACPI/WMI bus path (`PNP0C32`, `PNP0C14`, `quickstart/`) or tracking canonical device paths to avoid duplicate opens during re-enumeration. | **[CONFIRMED]** `dedicated-buttons/src/dell5323-buttons-daemon.py` (L156-L176) |
| **P4-3** | **HIGH (SECURITY)** | **World-writable `/tmp` fallback for predictable runtime files (`FIFO`, `PID`, `lock`, `cache`)** — `dell5323-audio-mode`, `dell5323-run-button3`, `dell5323-osd.py`, and `dell5323-button-config.py` all fall back to `/tmp/dell5323-*` when `XDG_RUNTIME_DIR` is unset, risking symlink/pre-creation interference on multi-user systems. | **[CONFIRMED]** `maxxaudio/src/dell5323-audio-mode` (L10), `dedicated-buttons/src/dell5323-run-button3` (L10), `dedicated-buttons/src/dell5323-osd.py` (L55), `dedicated-buttons/src/dell5323-button-config.py` (L65) |
| **P4-4** | **HIGH (SECURITY)** | **Unchecked `shell=True` / `bash -c` execution of user config values** — `dell5323-buttons-daemon.py` uses `subprocess.Popen(action_spec, shell=True)` and `dell5323-run-button3` uses `bash -c "$action"` for custom commands without sanitization or `shlex` tokenization. | **[CONFIRMED]** `dedicated-buttons/src/dell5323-buttons-daemon.py` (L152), `dedicated-buttons/src/dell5323-run-button3` (L152, L156) |
| **P4-5** | **MEDIUM (SECURITY)** | **`systemd-journal` group grants broad log read access** — Required on stock Secure-Boot kernels *only* because `dell-wmi` does not yet include `0xe02a -> KEY_PROG2` (`0001-platform-x86-dell-wmi-inspiron-5323-keys.patch`). Must be explicitly disclosed, avoided when native `KEY_PROG2` is available, and cleanly reversed on uninstall when added by our installer. | **[CONFIRMED]** `dedicated-buttons/scripts/install.sh` (L43-L45), `dedicated-buttons/patches/0001-platform-x86-dell-wmi-inspiron-5323-keys.patch` |
| **P4-6** | **LOW (COMPATIBILITY)** | **XWayland dependency in `dell5323-osd.py`** — Intentionally uses `GDK_BACKEND=x11` + `Gtk.WindowType.POPUP` (override-redirect) because GNOME Mutter ignores `skip_taskbar_hint` on Wayland `xdg_toplevel`, blocks `org.gnome.Shell.ShowOSD` via D-Bus allow-list, and does not implement `zwlr_layer_shell_v1`. Gracefully falls back to `CloseNotification` when XWayland is absent, though the fallback timeout & rationale should be clearly documented. | **[CONFIRMED]** `dedicated-buttons/src/dell5323-osd.py` (L41-L48) |

---

### Priority 5 — Alps Touchpad Refinement

| ID | Severity | Finding | Evidence & Affected Files |
| :---: | :---: | :--- | :--- |
| **P5-1** | **LOW-MEDIUM** | **Xorg config lacks hardware scope guard if manually copied** — `local-overrides.quirks` is strictly DMI-gated (`dmi:*svnDell*Inc.*:pnInspiron*5323*`), whereas Xorg `InputClass` (`99-dell5323-touchpad.conf`) matches any `AlpsPS/2` device (`MatchProduct "AlpsPS/2"`). Fine when installed via DMI-guarded `install.sh`, but must be clearly documented and cleanly tracked in the manifest. | **[CONFIRMED]** `alps-touchpad/configs/99-dell5323-touchpad.conf`, `alps-touchpad/configs/local-overrides.quirks` |
| **P5-2** | **LOW** | **Outdated `alps-touchpad/README.md` & semi-MT gesture boundaries** — README still says "verify Pinnacle vs Dolphin" even though `ALPS_PROTO_V5` Dolphin (`PROP=9` semi-MT) is confirmed, and should clearly note which multi-finger gestures are hardware-supported vs. limited by semi-MT. | **[CONFIRMED]** `alps-touchpad/README.md` |

---

### Priority 6 — Code Quality, Legacy Artifacts & Documentation Consistency

| ID | Severity | Finding | Evidence & Affected Files |
| :---: | :---: | :--- | :--- |
| **P6-1** | **MEDIUM** | **Legacy C/DKMS code sits in active `dedicated-buttons/src/` directory** — `dell5323_buttons.c`, `Makefile`, and `dkms.conf` are unused on Ubuntu 26.04 (upstream `quickstart` + `hwdb` replaced them), risking confusion about whether DKMS is required. | **[CONFIRMED]** `dedicated-buttons/src/{dell5323_buttons.c,Makefile,dkms.conf}` |
| **P6-2** | **MEDIUM** | **Outdated subproject READMEs** — `maxxaudio/README.md`, `dedicated-buttons/README.md`, and `alps-touchpad/README.md` lag behind the current `main` implementation (live `pw-cli` switcher, `!prog3` `force_release`, `dell5323-osd`, unified `install-all.sh`). | **[CONFIRMED]** `alps-touchpad/README.md`, `maxxaudio/README.md`, `dedicated-buttons/README.md` |
| **P6-3** | **LOW** | **No automated verification suite** — Repository lacks automated static checks (Python compilation/unit tests, bash syntax/lint checks, systemd unit validation, PipeWire/hwdb/quirks config validation, manifest backup/rollback unit tests). | **[CONFIRMED]** Repository tree |
| **P6-4** | **LOW** | **Untracked diagnostic text files in repo root** — `Inspiron-13Z-5323-Linux-Drivers.txt` and a duplicate `dell5323-linux-baseline-20261225-101232.txt` (already archived under `diagnostics/`) exist untracked in the working directory; preserved untouched. | **[CONFIRMED]** `git status` |

---

## 3. Files Requiring Modification (Summary)

- **New shared installer/manifest library:** `scripts/lib-dell5323-installer.sh` (centralized manifest `/var/lib/dell5323-drivers/manifest.json`, atomic original-file backups `/var/lib/dell5323-drivers/backups/`, permission/ownership capture, `gsettings` & group state tracking, dependency checks, private runtime-dir helper)
- **Unified & component installers/uninstallers:** `install-all.sh`, `uninstall-all.sh`, `alps-touchpad/scripts/{install,uninstall}.sh`, `maxxaudio/scripts/{install,uninstall}.sh`, `dedicated-buttons/scripts/{install,uninstall}.sh`
- **Project B audio architecture & gain staging:** `maxxaudio/configs/pipewire/dell5323-maxxaudio.conf`, `maxxaudio/configs/dell5323-maxxaudio.service`, `maxxaudio/src/dell5323-audio-mode`, move legacy static presets & optional tray to `maxxaudio/legacy/` (with clear READMEs)
- **Project C button reliability, OSD & security:** `dedicated-buttons/src/{dell5323-buttons-daemon.py,dell5323-run-button3,dell5323-osd.py,dell5323-button-config.py}`, move legacy C/DKMS fallback to `dedicated-buttons/legacy-dkms/` (with clear README)
- **Automated verification suite:** `tests/run-audit-tests.py` (Python + shell + systemd + config + manifest/rollback unit tests)
- **Documentation:** `OPTIMIZATION_PLAN.md`, `INSTALLATION.md`, `CHANGELOG.md`, `OPTIMIZATION_REPORT.md`, `README.md`, `DEVELOPMENT.md`, `TESTING.md`, `alps-touchpad/README.md`, `maxxaudio/README.md`, `dedicated-buttons/README.md`
