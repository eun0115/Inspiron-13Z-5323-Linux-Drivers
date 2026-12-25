# Dell Inspiron 13z 5323 – Linux Driver Reverse Engineering & Hardware Restoration

Native Linux hardware restoration project for the **Dell Inspiron 13z 5323**, developed by reverse-engineering the original Windows drivers (`Apfiltr.sys`, `CSLFDx64.sys`, `5B_MA4.mps`, Dell QuickSet, and ACPI `DSDT`) and validating every subsystem on physical hardware under **Ubuntu 26.04.1 LTS (Kernel 7.0.0-56-generic)**.

## Quick Install (All-in-One on `main`)

Everything is merged onto **`main`** — no branch switching needed!

```bash
git clone https://github.com/eun0115/Inspiron-13Z-5323-Linux-Drivers.git
cd Inspiron-13Z-5323-Linux-Drivers
sudo bash install-all.sh
```

Or to update an existing checkout:

```bash
cd ~/Inspiron-13Z-5323-Linux-Drivers
git checkout main && git pull
sudo bash install-all.sh
```

You can also install individual components anytime:

```bash
sudo bash install-all.sh --touchpad   # Project A: Alps Touchpad only
sudo bash install-all.sh --audio      # Project B: CS4213 + MaxxAudio 4 DSP only
sudo bash install-all.sh --buttons    # Project C: Three Dedicated Buttons only
```

Safe complete rollback:

```bash
sudo bash uninstall-all.sh
```

## Target Hardware (Confirmed via Windows & Linux Dumps)

- **System:** Dell Inspiron 13z 5323 (`Dell Inc.` / `Inspiron 5323`, Baseboard `0J4MPR A00`, Subsystem `1028:055B`)
- **CPU / GPU:** Intel Core i3-3217U / Intel HD Graphics 4000
- **BIOS:** Dell A18 (`2013-09-25`)
- **Touchpad:** Alps PS/2 GlidePoint (`ACPI\DLL055B`, `ALPS_PROTO_V5` Dolphin, `79×42 mm` active area)
- **Audio:** Cirrus Logic **CS4213** (`VEN_1013&DEV_4213&SUBSYS_1028055B`) + Waves **MaxxAudio 4** (`5B_MA4.mps`)
- **Dedicated Physical Buttons:**
  1. **Button 1 (Settings/Gears):** `PNP0C32:00` (`Quickstart Button 1`) → Opens native GTK4/GTK3 Instant Launch mapper (`dell5323-button-config`)
  2. **Button 2 (MaxxAudio):** Dell WMI `0x0000 / 0xe02a` → Live-cycles MaxxAudio 4 DSP modes (`dell5323-audio-mode cycle`) without stopping playback
  3. **Button 3 (Instant Launch):** PS/2 `atkbd` scancode `0x60` (`KEY_PROG3` / `XF86Launch3`) → Toggles Microphone Mute by default (remappable via Button 1)

## Subprojects

| Subproject | Directory | Implementation | Status |
| :--- | :--- | :--- | :--- |
| Phase 0 Recon Toolkit | [`windows-tools/`](windows-tools/) | Read-only Windows hardware & driver collection toolkit | Complete |
| Project A: Alps Touchpad | [`alps-touchpad/`](alps-touchpad/) | `libinput` quirks (`79x42`, `8:5` light pressure/tap, internal DWT) + GNOME defaults | Verified Working (On Par with Windows) |
| Project B: Cirrus Logic + MaxxAudio 4 | [`maxxaudio/`](maxxaudio/) | CS4213 HDA `InitVerbs` early-patch + persistent 11-node PipeWire `filter-chain` updated live via `pw-cli` + top-bar icon | Verified Working (Perfect) |
| Project C: Dedicated Buttons | [`dedicated-buttons/`](dedicated-buttons/) | Zero-DKMS Secure-Boot-safe `!prog3` `hwdb` + `uaccess` + daemon + GTK3/4 remapper + Instant Launch floating icon OSD | Verified Working |

## Repository Layout

```text
Inspiron-13Z-5323-Linux-Drivers/
├── install-all.sh          # One-command unified installer (--all/--touchpad/--audio/--buttons)
├── uninstall-all.sh        # One-command safe rollback
├── README.md
├── HARDWARE.md             # Confirmed hardware reference database
├── REVERSE_ENGINEERING.md  # Windows driver binary & DSDT reverse-engineering notes
├── DEVELOPMENT.md          # Engineering log & architecture decisions
├── TESTING.md              # Ubuntu 26.04 live hardware validation log
├── windows-tools/          # Phase 0 Windows reconnaissance scripts
├── alps-touchpad/          # Project A: Alps touchpad Linux implementation
├── maxxaudio/              # Project B: Cirrus Logic & MaxxAudio 4 Linux implementation
├── dedicated-buttons/      # Project C: Three dedicated physical buttons
├── diagnostics/            # Unified Linux baseline probe & archived Dell baseline report
└── documentation/          # Deep-dive technical notes
```

## Development Environment Separation

- **Development Workstation:** ASUS TUF Gaming F15 FX506HC (coding, binary analysis, Git, documentation)
- **Validation Target:** Dell Inspiron 13z 5323 (exclusive hardware target)

## License

See [`LICENSE`](LICENSE).
