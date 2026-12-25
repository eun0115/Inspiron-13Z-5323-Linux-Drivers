# Project C — Three Dedicated Physical Laptop Buttons

**Target Hardware:** Dell Inspiron 13z 5323 (three dedicated physical top/chassis buttons)  
**Reference Windows Package:** `Application_MJ4NJ_WN_11.1.37_A06.EXE` (Dell QuickSet `11.1.37`, `A06`) + ACPI/WMI/EC tables  
**Status:** Pending Phase 0 live Windows hardware dump and manual button behavior observations.

## Planned Structure
- `src/` — Kernel ACPI/WMI/input driver patches or lightweight userspace event daemon
- `configs/` — `udev` hwdb keymap rules, systemd user/system units, button action configs
- `scripts/` — Event diagnostic capture (`evtest`/`acpi_listen`/WMI) and safe install/rollback scripts
