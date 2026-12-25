# Dell Inspiron 13z 5323 – Linux Driver Reverse Engineering & Hardware Restoration

Native Linux hardware restoration project for the **Dell Inspiron 13z 5323**, built by reverse-engineering the original Windows drivers (`Apfiltr.sys`, `CSLFDx64.sys`, `5B_MA4.mps`, Dell QuickSet, and ACPI `DSDT`) and validating every subsystem on physical hardware under **Ubuntu 26.04.1 LTS (Kernel 7.0.0-56-generic, Secure Boot enabled)**.

## Quick Install (All-in-One)

```bash
git clone https://github.com/eun0115/Inspiron-13Z-5323-Linux-Drivers.git
cd Inspiron-13Z-5323-Linux-Drivers
sudo bash install-all.sh
```

Selective install & manifest status:

```bash
sudo bash install-all.sh --touchpad   # Project A: Alps Touchpad only
sudo bash install-all.sh --audio      # Project B: CS4213 + MaxxAudio 4 DSP only
sudo bash install-all.sh --buttons    # Project C: Three Dedicated Buttons only
bash install-all.sh --status          # Show centralized installation manifest
```

Exact manifest-driven rollback:

```bash
sudo bash uninstall-all.sh
```

See [`INSTALLATION.md`](INSTALLATION.md) for prerequisites, manifest/backup details, security notes, and DSP preamp tuning.

## Target Hardware (Confirmed via Windows & Linux Dumps)

- **System:** Dell Inspiron 13z 5323 (`Dell Inc.` / `Inspiron 5323`, Baseboard `0J4MPR A00`, Subsystem `1028:055B`)
- **CPU / GPU:** Intel Core i3-3217U / Intel HD Graphics 4000
- **BIOS:** Dell A18 (`2013-09-25`)
- **Touchpad:** Alps PS/2 GlidePoint (`ACPI\DLL055B`, `ALPS_PROTO_V5` Dolphin, `79×42 mm` active area, semi-MT)
- **Audio:** Cirrus Logic **CS4213** (`VEN_1013&DEV_4213&SUBSYS_1028055B`) + Waves **MaxxAudio 4** (`5B_MA4.mps`)
- **Dedicated Physical Buttons:**
  1. **Button 1 (Settings/Gears):** `PNP0C32:00` (`Quickstart Button 1`) → Opens native GTK3/GTK4-Cairo Instant Launch mapper (`dell5323-button-config`)
  2. **Button 2 (MaxxAudio):** Dell WMI `0x0000 / 0xe02a` → Live-cycles MaxxAudio 4 PipeWire DSP modes (`dell5323-audio-mode cycle`) + floating icon OSD without stopping playback
  3. **Button 3 (Instant Launch):** PS/2 `atkbd` scancode `0x60` (`!KEY_PROG3` with `force_release`) → Toggles Microphone Mute by default (remappable via Button 1) + floating icon OSD

## Subprojects & Validation Status

| Subproject | Directory | Implementation | Hardware Validation Status |
| :--- | :--- | :--- | :--- |
| Phase 0 Recon Toolkit | [`windows-tools/`](windows-tools/) | Read-only elevated Windows hardware & driver collection toolkit | Confirmed (Dell 5323 Win10 dump captured) |
| Project A: Alps Touchpad | [`alps-touchpad/`](alps-touchpad/) | DMI-scoped `libinput` quirks (`79x42`, `8:5` pressure/tap, internal DWT) + GNOME defaults | Baseline confirmed on par with Windows *(manifest rollback pending re-test)* |
| Project B: CS4213 + MaxxAudio 4 | [`maxxaudio/`](maxxaudio/) | CS4213 HDA `InitVerbs` early-patch + persistent PipeWire client `filter-chain` (`1024/48000`) + live `pw-cli` switcher & preamp + floating icon OSD | Baseline confirmed working *(hardened gain/preamp/restore pending re-test)* |
| Project C: Dedicated Buttons | [`dedicated-buttons/`](dedicated-buttons/) | Zero-DKMS Secure-Boot-safe `!prog3` hwdb + scoped `uaccess` + resilient daemon + GTK3/4 mapper + taskbar-free floating icon OSD | Baseline confirmed working *(reconnect & security hardening pending re-test)* |

## Repository Layout

```text
Inspiron-13Z-5323-Linux-Drivers/
├── install-all.sh             # Unified manifest-backed installer (--all/--touchpad/--audio/--buttons/--status)
├── uninstall-all.sh           # Unified manifest-backed rollback
├── scripts/                   # Shared installer library & atomic JSON manifest engine
├── tests/                     # Automated static, security, config & rollback verification suite
├── alps-touchpad/             # Project A: Alps touchpad Linux implementation
├── maxxaudio/                 # Project B: Cirrus Logic CS4213 & MaxxAudio 4 DSP
├── dedicated-buttons/         # Project C: Three dedicated physical buttons (+ legacy-dkms/ archive)
├── diagnostics/               # Unified Linux baseline probe & archived Dell baseline report
├── windows-tools/             # Phase 0 Windows reconnaissance scripts
├── INSTALLATION.md            # Detailed install, security, preamp & rollback guide
├── HARDWARE.md                # Confirmed hardware reference database
├── REVERSE_ENGINEERING.md     # Windows driver binary & DSDT reverse-engineering notes
├── DEVELOPMENT.md             # Engineering log & architecture decisions
├── TESTING.md                 # Ubuntu 26.04 live hardware validation log
├── AUDIT_REPORT.md            # Engineering audit findings
├── OPTIMIZATION_PLAN.md       # Phased optimization plan
├── OPTIMIZATION_REPORT.md     # Final optimization & verification report
└── CHANGELOG.md               # Release & change history
```

## Automated Verification (Workstation-Safe)

```bash
python3 tests/run-audit-tests.py
```

## Hardware Separation Policy

- **Development Workstation:** ASUS TUF Gaming F15 FX506HC (reverse engineering, coding, static verification, Git)
- **Validation Target:** Dell Inspiron 13z 5323 (exclusive hardware target)

## License

See [`LICENSE`](LICENSE).
