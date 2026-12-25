# Dell Inspiron 13z 5323 – Linux Driver Reverse Engineering & Hardware Restoration

Native Linux hardware restoration project for the **Dell Inspiron 13z 5323**, developed by reverse-engineering the original Windows drivers and hardware interfaces.

> [!IMPORTANT]
> **Current Project Phase:** Phase 0 — Windows Hardware Reconnaissance & Driver Preservation.
> Linux driver development will begin only after live Windows hardware dumps from the target Dell Inspiron 13z 5323 have been collected and analyzed.

## Target Hardware

- **System:** Dell Inspiron 13z 5323 (exclusive hardware target)
- **CPU:** Intel Core i3-3217U
- **GPU:** Intel HD Graphics 4000
- **RAM:** 16 GB
- **BIOS:** Dell A18
- **Touchpad:** Alps pointing device *(exact hardware ID and protocol pending Phase 0 verification)*
- **Audio:** Cirrus Logic HD Audio + Waves MaxxAudio *(exact codec ID and pin/APO configuration pending Phase 0 verification)*
- **Controls:** Three dedicated physical laptop buttons *(interfaces and event paths pending Phase 0 verification)*
- **Networking:** 100 Mbps Ethernet, Intel Centrino Wireless-N 2230

## Development Environment Separation

- **Development Workstation:** ASUS TUF Gaming F15 FX506HC (coding, binary analysis, compilation, documentation)
- **Validation Target:** Dell Inspiron 13z 5323 (Windows reconnaissance, Ubuntu testing, hardware validation)

No ASUS FX506HC hardware identifiers, drivers, or behaviors are ever used as references for the Dell target.

## Subprojects

| Subproject | Directory | Goal | Status |
| :--- | :--- | :--- | :--- |
| Phase 0 Recon Toolkit | [`windows-tools/`](windows-tools/) | Read-only Windows hardware & driver collection toolkit | Ready for execution on Dell |
| Project A: Alps Touchpad | [`alps-touchpad/`](alps-touchpad/) | Restore multi-touch, scrolling, gestures, palm rejection, and configuration | Pending Phase 0 dump |
| Project B: Cirrus Logic + MaxxAudio | [`maxxaudio/`](maxxaudio/) | Restore codec integration, tuning profiles, and audio enhancements | Pending Phase 0 dump |
| Project C: Dedicated Buttons | [`dedicated-buttons/`](dedicated-buttons/) | Restore all three dedicated physical laptop buttons | Pending Phase 0 dump |

## Repository Layout

```text
Inspiron-13Z-5323-Linux-Drivers/
├── README.md
├── HARDWARE.md
├── REVERSE_ENGINEERING.md
├── DEVELOPMENT.md
├── TESTING.md
├── LICENSE
├── windows-tools/          # Phase 0 Windows reconnaissance scripts
├── alps-touchpad/          # Project A: Alps touchpad Linux implementation
├── maxxaudio/              # Project B: Cirrus Logic & MaxxAudio Linux implementation
├── dedicated-buttons/      # Project C: Three dedicated physical buttons
├── diagnostics/            # Hardware dump summaries and SHA-256 inventories
└── documentation/          # Deep-dive technical notes and protocol docs
```

## Documentation Index

- [`HARDWARE.md`](HARDWARE.md) — Target hardware reference database (populated from Phase 0 Windows dumps)
- [`REVERSE_ENGINEERING.md`](REVERSE_ENGINEERING.md) — Original Windows driver inventory and reverse-engineering findings
- [`DEVELOPMENT.md`](DEVELOPMENT.md) — Engineering log, architecture decisions, and build instructions
- [`TESTING.md`](TESTING.md) — Ubuntu / Linux test matrix, procedures, and hardware validation results
- [`windows-tools/README.md`](windows-tools/README.md) — Instructions for running Phase 0 collection on the Dell under Windows

## Linux Compatibility Target

- **Initial test distribution:** Ubuntu (installed only after Phase 0 preservation is complete)
- **Design target:** Standard upstream Linux interfaces (kernel input/ALSA/ACPI/WMI, libinput, PipeWire/ALSA UCM, DKMS where needed) compatible across mainstream Linux distributions.

## License

See [`LICENSE`](LICENSE).
