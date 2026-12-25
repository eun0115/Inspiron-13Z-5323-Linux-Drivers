# Hardware Reference Database — Dell Inspiron 13z 5323

> [!NOTE]
> All entries in this document must originate exclusively from the **Dell Inspiron 13z 5323** hardware reconnaissance dump or verified Dell Inspiron 13z 5323 firmware/driver artifacts. Unverified fields remain explicitly marked as `TBD (Pending Phase 0 Dump)`.

## 1. System & Firmware Summary

| Field | Value | Verification Status |
| :--- | :--- | :--- |
| Manufacturer | Dell Inc. | Confirmed (User Specification) |
| Model | Inspiron 13z 5323 | Confirmed (User Specification) |
| Motherboard / Board ID | `TBD (Pending Phase 0 Dump)` | Pending |
| BIOS Version | Dell A18 | Confirmed (User Specification) |
| BIOS Release Date | `TBD (Pending Phase 0 Dump)` | Pending |
| CPU | Intel Core i3-3217U | Confirmed (User Specification) |
| GPU | Intel HD Graphics 4000 | Confirmed (User Specification) |
| RAM | 16 GB | Confirmed (User Specification) |
| Ethernet | 100 Mbps Ethernet (`PCI ID TBD`) | Pending |
| Wireless | Intel Centrino Wireless-N 2230 (`PCI ID TBD`) | Pending |

## 2. Alps Touchpad Subsystem

| Field | Value | Verification Status |
| :--- | :--- | :--- |
| Device Name | Alps Pointing Device | Confirmed (User Specification) |
| Bus / Interface | `TBD (PS/2 vs I2C vs USB — verify in Phase 0)` | Pending |
| Hardware IDs | `TBD (Pending Phase 0 Dump)` | Pending |
| Compatible IDs | `TBD (Pending Phase 0 Dump)` | Pending |
| Device Instance Path | `TBD (Pending Phase 0 Dump)` | Pending |
| Hardware Revision / E7-EC Signature | `TBD (Pending Phase 0 / Linux probe)` | Pending |
| Windows Driver Version | `8.1200.101.214` (Dell `A02`, `FGG85X02-00`) — package supplied; live binding TBD | Package Confirmed |

## 3. Cirrus Logic Audio & MaxxAudio Subsystem

| Field | Value | Verification Status |
| :--- | :--- | :--- |
| Audio Controller (PCI) | `TBD (Pending Phase 0 Dump)` | Pending |
| Audio Codec (HDA) | Cirrus Logic (`CS420x` family referenced in driver catalog; exact HDA VID/PID/SUBSYS TBD) | Pending |
| Subsystem ID | `TBD (Pending Phase 0 Dump)` | Pending |
| Pin Complex Configuration | `TBD (Pending Phase 0 Dump / Registry & HDA codec dump)` | Pending |
| Windows Driver Version | `6.24.11.0` (Dell `A03`, `G94F5X01-00`) — package supplied; live binding TBD | Package Confirmed |
| Active MaxxAudio Profile (`.mps`) | `TBD (Verify active profile via MMDevices registry export)` | Pending |

## 4. Three Dedicated Physical Laptop Buttons

| Button | Physical Position / Icon | Observed Windows Behavior | Interface (ACPI / WMI / EC / Scan Code) | Driver / Software Dependency |
| :--- | :--- | :--- | :--- | :--- |
| Button 1 | `TBD (User observation)` | `TBD` | `TBD (Pending Phase 0 Dump)` | `TBD (Check Dell QuickSet 11.1.37)` |
| Button 2 | `TBD (User observation)` | `TBD` | `TBD (Pending Phase 0 Dump)` | `TBD` |
| Button 3 | `TBD (User observation)` | `TBD` | `TBD (Pending Phase 0 Dump)` | `TBD` |

## 5. ACPI, WMI & Embedded Controller

| Component | Identifier / Details | Verification Status |
| :--- | :--- | :--- |
| ACPI Tables Exported | `TBD (DSDT, SSDTs, FADT, ECDT via Phase 0 toolkit)` | Pending |
| WMI Device (`PNP0C14`) | `TBD (Pending Phase 0 Dump)` | Pending |
| Embedded Controller (`PNP0C09`) | `TBD (Pending Phase 0 Dump)` | Pending |
| Dell WMI GUIDs | `TBD (Pending DSDT/MOF analysis)` | Pending |

## 6. PCI, USB, SMBus & I2C Inventory

`TBD — will be populated automatically from 06-ACPI-WMI-EC/ and 09-Reports-and-Logs/ after running the Phase 0 collection toolkit on the Dell Inspiron 13z 5323.`
