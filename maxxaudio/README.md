# Project B — Cirrus Logic Audio & Dell MaxxAudio Linux Restoration

**Target Hardware:** Dell Inspiron 13z 5323 Cirrus Logic HD Audio Codec + Waves MaxxAudio  
**Reference Windows Package:** `Audio_Driver_G94F5_WN_6.24.11.0_A03.EXE` (`6.24.11.0`, `A03`)  
**Status:** Pending Phase 0 live Windows hardware dump from the Dell Inspiron 13z 5323.

## Planned Structure
- `src/` — Linux audio tooling, codec verb/quirk code, or PipeWire/DSP profile utilities
- `configs/` — ALSA UCM profiles, HDA pin/firmware patches, PipeWire/EasyEffects filter chains
- `scripts/` — Audio codec capture, profile switching, and safe install/rollback scripts
