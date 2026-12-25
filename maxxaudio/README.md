# Project B — Cirrus Logic CS4213 & Waves MaxxAudio 4 (`5B_MA4`) Linux Restoration

## Confirmed Hardware & Reverse-Engineering Findings

- **Audio Controller:** Intel 7 Series / C216 Panther Point HDA (`PCI\VEN_8086&DEV_1E20&SUBSYS_055B1028`)
- **Codec:** **Cirrus Logic CS4213** (`HDAUDIO\FUNC_01&VEN_1013&DEV_4213&SUBSYS_1028055B&REV_1001`)
- **Hardware vs. Software Architecture:**
  - The CS4213 has **no onboard MaxxAudio hardware DSP**.
  - `CSLFDx64.sys` sends exact HDA initialization verbs (`0x00170500`, `0x00970301`, `0x00950001/0x00940400`, `0x00950005/0x00940200`) to the CS4213 vendor widget (`NID 0x09`).
  - Waves MaxxAudio 4 (`5B_MA4.mps`, 188,383 bytes) runs in Windows userspace APOs (`MaxxAudioAPO4064.dll` / `MaxxAudioAPOShell64.dll`).

## Native Linux Architecture (Zero Proprietary Windows Blobs)

1. **Kernel / ALSA HDA Early Patch (`configs/dell-5323-cs4213.fw`):** Applies the exact decoded CS4213 `InitVerbs` cleanly via standard upstream `snd-hda-intel patch=dell-5323-cs4213.fw`.
2. **Native PipeWire `filter-chain` DSP (`configs/pipewire/*.conf`):** Reconstructs all 5 internal speaker modes (`MaxxSense`, `Music`, `Movies`, `Voice`, `Gaming`) + `Off` bypass directly from the decoded IEEE-754 double-precision EQ parameters of `5B_MA4.mps` using PipeWire's built-in biquad filters (zero external LADSPA/LV2 plugin dependencies required).
3. **Mode Switcher (`src/dell5323-audio-mode`):** Cycles modes cleanly via systemd user service `dell5323-maxxaudio.service` and displays a desktop OSD notification. Integrates directly with **Dedicated Physical Button #2 (Maxx button)** from Project C.

> [!NOTE]
> **Known Limitation:** Proprietary Waves MaxxBass harmonic synthesis and proprietary multiband dynamics algorithms cannot be replicated bit-identically without proprietary code; this implementation uses the exact speaker-protection high-pass (`224–301 Hz`), exact 7-band chassis resonance correction notches from `5B_MA4.mps`, and matched low/high shelving contours.

## Usage on Ubuntu (Dell Inspiron 13z 5323)

### 1. Capture Baseline Codec Dump First
```bash
sudo bash scripts/probe-audio.sh
```
Send `audio-probe-*.txt` back to the ASUS FX506HC workstation so we can verify `/proc/asound/card0/codec#0` pin configs (headphone/mic jack sensing) against Windows overrides.

### 2. Install & Reboot
```bash
sudo bash scripts/install.sh
sudo reboot
```

### 3. Switch MaxxAudio Modes
```bash
dell5323-audio-mode get
dell5323-audio-mode set music
dell5323-audio-mode cycle
```

### 4. Rollback
```bash
sudo bash scripts/uninstall.sh
```

## Minimum Kernel / Dependencies
- Linux kernel `5.15+` (`snd-hda-intel`, `snd-hda-codec-cirrus`)
- PipeWire `0.3.48+` (standard on Ubuntu 22.10+ / 24.04 LTS+)
- Optional: `libnotify-bin` (`notify-send`) for desktop OSD notifications
