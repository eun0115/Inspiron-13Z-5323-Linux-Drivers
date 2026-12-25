# Development Log — Dell Inspiron 13z 5323 Linux Drivers

## 1. Hardware & Workflow Separation

- **Workstation:** ASUS TUF Gaming F15 FX506HC (reverse engineering, coding, Git, documentation)
- **Target Hardware:** Dell Inspiron 13z 5323 (`Dell Inc.` / `Inspiron 5323`, `0J4MPR`, BIOS `A18`, Core i3-3217U, Intel HD Graphics 4000, Subsystem `1028:055B`)
- **Branching & Integration:**
  - Feature branches (`project-a/alps-touchpad`, `project-b/maxxaudio-cirrus`, `project-c/dedicated-buttons`) were developed and validated independently, then merged cleanly into `main` with unified [`install-all.sh`](install-all.sh) and [`uninstall-all.sh`](uninstall-all.sh).

## 2. Completed Milestones

### Phase 0: Windows Hardware Reconnaissance & Driver Preservation (Complete)
- [x] Inventoried original Dell packages (`Alps 8.1200.101.214 A02`, `MaxxAudio/Cirrus 6.24.11.0 A03`, `QuickSet 11.1.37 A06`)
- [x] Built and ran elevated read-only PowerShell collection toolkit (`windows-tools/`) on the target Dell
- [x] Extracted `DSDT` (`DELL__ / IVB-CPT`, 41,052 B), decoded `AMW0` WMI GUIDs, 24 EC-to-WMI `_Qxx` handlers, CS4213 HDA `InitVerbs`, and all 132 preset blocks in `5B_MA4.mps`
- [x] Documented all hardware IDs and RE findings in [`HARDWARE.md`](HARDWARE.md) and [`REVERSE_ENGINEERING.md`](REVERSE_ENGINEERING.md)

### Phase 1 & 2: Native Linux Implementation & Ubuntu 26.04.1 LTS Validation (Complete)
- [x] Captured Ubuntu 26.04.1 LTS (`7.0.0-56-generic`, PipeWire `1.6.2`) baseline in [`diagnostics/dell5323-linux-baseline-20261225-101232.txt`](diagnostics/dell5323-linux-baseline-20261225-101232.txt)
- [x] **Project A — Alps Touchpad (`alps-touchpad/`):**
  - DMI-wildcard `libinput` quirk (`dmi:*svnDell*Inc.*:pnInspiron*5323*`, `79x42 mm` physical size from `Apfiltr.inf`, `AttrPressureRange=8:5`, `AttrPalmPressureThreshold=120`, internal PS/2 keyboard DWT pairing)
  - GNOME defaults (`tap-to-click`, `tap-and-drag`, two-finger scrolling, `speed=0.35`)
- [x] **Project B — Cirrus Logic CS4213 + MaxxAudio 4 (`maxxaudio/`):**
  - ALSA `snd-hda-intel` early-patch firmware (`dell-5323-cs4213.fw`) applying exact Windows `CSLFDx64.sys` `InitVerbs` (`NID 0x01` & `NID 0x09`)
  - Persistent 11-node PipeWire client `filter-chain` (`core.daemon = false`, `dell5323-maxxaudio.conf`, `node.latency = "1024/48000"` = **21.33 ms** configured buffer period; total end-to-end latency is ≥ 21.33 ms) bound to `pipewire.service` (`BindsTo=pipewire.service`)
  - Exact decoded `5B_MA4.mps` speaker presets (`MaxxSense`, `Music`, `Movies`, `Voice`, `Gaming`, `Off`) with conservative default makeup gain (`+3.0/+3.5 dB`) + live configurable preamp (`dell5323-audio-mode preamp [dB]`, clamped `[-12.0, +6.0] dB`) and unity CS4213 hardware sink routing
  - Pure-bash live switcher (`dell5323-audio-mode`, fast CLI execution via cached PipeWire node ID + `pw-cli set-param`, zero playback interruption) + shared bottom-center floating icon OSD (`dell5323-osd`, 1.5 s auto-hide)
- [x] **Project C — Three Dedicated Physical Buttons (`dedicated-buttons/`):**
  - Zero-DKMS, Secure-Boot-safe implementation (`legacy-dkms/` archived separately):
    - Button 1 (Settings/Gears): `Quickstart Button 1` (`PNP0C32:00`) → GTK 3/4 Instant Launch mapper (`dell5323-button-config`, `GSK_RENDERER=cairo` fallback safe on Ivy Bridge HD 4000)
    - Button 2 (MaxxAudio): auto-restarting `dell_wmi 0xe02a` journal watcher (+ upstream `dell-wmi` patch in `patches/`) → live `dell5323-audio-mode cycle`
    - Button 3 (Instant Launch / Mic Mute): `udev` hwdb `KEYBOARD_KEY_60=!prog3` (`atkbd` `force_release` fixing the EC's missing break scancode) + GNOME `Launch3` binding + pure-bash runner (`dell5323-run-button3`, 200 ms `flock -n` guard, `shlex` custom-command launch) + taskbar-free XWayland override-redirect bottom-center floating icon OSD (`dell5323-osd`)
- [x] **Audit & Stabilization (`feature/stability-and-optimization`):**
  - Centralized atomic JSON manifest + `0700` original-file backup & exact rollback (`scripts/manifest_helper.py`, `scripts/lib-dell5323-installer.sh`)
  - Automated static, security, config, and rollback verification suite (`tests/run-audit-tests.py`, 197/197 passing on ASUS FX506HC)

## 3. Compatibility & Remaining Limitations

- **Verified OS / Kernel:** Ubuntu 26.04.1 LTS, Kernel `7.0.0-56-generic`, PipeWire `1.6.2`, WirePlumber `1.6.2`, GNOME Wayland + XWayland (Secure Boot enabled).
- **Upstreamable artifacts:**
  - `dedicated-buttons/configs/90-dell5323-buttons.hwdb` (`KEYBOARD_KEY_60=!prog3` for `systemd` `60-keyboard.hwdb`)
  - `dedicated-buttons/patches/0001-platform-x86-dell-wmi-inspiron-5323-keys.patch` (for `drivers/platform/x86/dell/dell-wmi-base.c`)
- **Known Scope Boundaries:**
  - Waves proprietary nonlinear dynamics algorithms (MaxxBass harmonic synthesis, MaxxTreble exciter, MaxxStereo spatializer) are approximated via linear PipeWire biquad shelves + makeup gain rather than binary Windows APO blobs.
  - Headphone jack detection uses standard `snd_hda_codec_cs421x` pin auto-switching; the 6 PipeWire profiles target internal speakers (`5B_MA4.mps` speaker presets) and can be bypassed instantly via `Off (Bypass)`.
