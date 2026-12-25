# Project B — Cirrus Logic CS4213 & Waves MaxxAudio 4 (`5B_MA4`) Linux Restoration

## Confirmed Hardware & Reverse-Engineering Findings

- **Audio Controller:** Intel 7 Series / C216 Panther Point HDA (`PCI\VEN_8086&DEV_1E20&SUBSYS_055B1028`)
- **Codec:** **Cirrus Logic CS4213** (`HDAUDIO\FUNC_01&VEN_1013&DEV_4213&SUBSYS_1028055B&REV_1001`)
- **Hardware vs. Software Split:**
  - The CS4213 has **no onboard MaxxAudio hardware DSP**.
  - `CSLFDx64.sys` sends exact HDA initialization verbs (`0x00170500`, `0x00970301`, `0x00950001/0x00940400`, `0x00950005/0x00940200`) to `NID 0x01` & vendor widget `NID 0x09` (`ncoeff=38`).
  - Waves MaxxAudio 4 (`5B_MA4.mps`, 188,383 bytes) runs in Windows userspace APOs (`MaxxAudioAPO4064.dll` / `MaxxAudioAPOShell64.dll`).

## Native Linux Architecture (Zero Proprietary Windows Blobs)

1. **ALSA HDA Early Patch (`configs/dell-5323-cs4213.fw` + `dell-5323-cs4213.conf`):** Applies the exact decoded CS4213 `InitVerbs` via upstream `snd-hda-intel patch=dell-5323-cs4213.fw`.
2. **Persistent PipeWire Client Filter-Chain (`configs/pipewire/dell5323-maxxaudio.conf` + `dell5323-maxxaudio.service`):**
   - Runs as a standard PipeWire **client** (`core.daemon = false`, official `pipewire -c filter-chain.conf` pattern) bound to `pipewire.service` (`BindsTo=pipewire.service`). Does **not** create a competing PipeWire server.
   - Configured DSP buffer period: **`1024/48000` (21.33 ms)**; total end-to-end audio latency is ≥ 21.33 ms plus PipeWire/ALSA scheduling overhead.
   - Uses 11 built-in PipeWire biquad nodes (`hpf`, `bass`, `eq1..eq7`, `treb`, `gain`) — zero mandatory external LADSPA/LV2 plugin dependencies.
3. **Zero-Interruption Live Switcher & Preamp (`src/dell5323-audio-mode`):**
   - Updates all 11 biquads **in-place via `pw-cli set-param <node-id> Props`** using a cached PipeWire node ID — active playback never stops or disconnects when cycling modes (`MaxxSense`, `Music`, `Movies`, `Voice`, `Gaming`, `Off`).
   - Triggers the shared bottom-center floating Icon OSD (`dell5323-osd`, 1.5 s auto-hide).
   - **Safe Gain Staging & Preamp:** Default flat makeup gain is a conservative `+3.0 dB` (`+3.5 dB` for `Voice`, `0.0 dB` for `Off` bypass) to reduce `0 dBFS` digital clipping risk on full-scale tracks. Users can tune preamp offset live via `dell5323-audio-mode preamp [dB]` (clamped to `[-12.0, +6.0] dB`).

> [!NOTE]
> **Honest Engineering Boundaries:**
> - The `224–301 Hz` high-pass filter (`5B_MA4.mps`) reduces low-frequency sub-bass excursion energy; it is **not** a complete physical thermal or speaker-excursion protection limiter.
> - Stock PipeWire built-in filter nodes do not include a lookahead true-peak limiter without external plugins (e.g., `swh-plugins` or `lsp-plugins`). Keep preamp conservative if playing mastered `0 dBFS` tracks at 100% system volume.
> - Proprietary Waves nonlinear algorithms (MaxxBass harmonic synthesis, multiband MaxxVolume) are approximated via linear shelving + makeup gain rather than Windows binary blobs.

## Usage

```bash
sudo bash scripts/install.sh           # Or from repo root: sudo bash install-all.sh --audio
dell5323-audio-mode status             # Inspect mode, preamp, buffer period & live PipeWire nodes
dell5323-audio-mode cycle              # Cycle DSP modes live without stopping playback
dell5323-audio-mode preamp +1.5        # Adjust DSP preamp live (clamped [-12.0, +6.0] dB)
dell5323-audio-mode set off            # Switch to flat unity bypass
sudo bash scripts/uninstall.sh         # Exact manifest-driven rollback
```

- Archived legacy static presets: `legacy/static-presets/` (not installed)
- Optional top-bar tray icon: `optional/tray/` (not installed by default)
