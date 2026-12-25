# Project A — Dell Alps Touchpad Linux Restoration

**Target Hardware:** Dell Inspiron 13z 5323 Alps Touchpad  
**Reference Windows Package:** `Input_Driver_FGG85_WN_8.1200.101.214_A02.EXE` (`8.1200.101.214`, `A02`)  
**Status:** Pending Phase 0 live Windows hardware dump from the Dell Inspiron 13z 5323.

## Planned Structure
- `src/` — Kernel module or userspace helper source (if required after hardware analysis)
- `patches/` — Upstream-targeted Linux kernel / `psmouse` (`alps.c`) / `libinput` quirks or patches
- `scripts/` — Build, DKMS, diagnostic capture, and safe install/rollback scripts
