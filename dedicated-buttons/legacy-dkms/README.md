# Legacy / Experimental DKMS Fallback (`dell5323_buttons.c`)

> [!IMPORTANT]
> **Status: LEGACY / UNUSED ON UBUNTU 26.04 LTS.**
> This out-of-tree kernel module is **NOT installed or used** by `install-all.sh` or `dedicated-buttons/scripts/install.sh`.

## Why This Is Kept Here Only as a Legacy Fallback

On standard Linux distributions built with `CONFIG_ACPI_QUICKSTART=m/y` (including Ubuntu 24.04/26.04), the upstream `quickstart` kernel driver already binds to `ACPI\PNP0C32` (`MBT1` / `MBT_`), and standard `udev` `hwdb` (`KEYBOARD_KEY_60=!prog3`) handles Button 3 cleanly without any out-of-tree kernel module or Secure Boot MOK signing.

This directory is retained solely as a reference fallback for minimal custom kernels compiled without `CONFIG_ACPI_QUICKSTART`.
