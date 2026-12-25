# Development Log — Dell Inspiron 13z 5323 Linux Drivers

## 1. Workflow & Branching Policy

- **Workstation:** ASUS TUF Gaming F15 FX506HC (development, analysis, builds)
- **Target Hardware:** Dell Inspiron 13z 5323 (data collection, testing, validation)
- **Branch Isolation:**
  - `main` — Core documentation, Phase 0 reconnaissance toolkit, validated integrations
  - `project-a/alps-touchpad` — Alps touchpad reverse engineering and Linux implementation
  - `project-b/maxxaudio-cirrus` — Cirrus Logic codec and MaxxAudio Linux restoration
  - `project-c/dedicated-buttons` — Three dedicated physical buttons implementation

## 2. Milestones & Progress

### Phase 0: Windows Hardware Reconnaissance & Driver Preservation (Active)
- [x] Initialize repository structure and core documentation
- [x] Inventory supplied Dell packages (`Alps A02`, `MaxxAudio/Cirrus A03`, `QuickSet A06`)
- [x] Create read-only PowerShell hardware reconnaissance & driver collection toolkit in `windows-tools/`
- [ ] Run Phase 0 toolkit on the Dell Inspiron 13z 5323 under Windows
- [ ] Transfer `Inspiron-13Z-5323-Hardware-Dump.zip` to the ASUS FX506HC workstation
- [ ] Populate `HARDWARE.md` and begin anchored reverse engineering in `REVERSE_ENGINEERING.md`

### Phase 1: Reverse Engineering & Architecture Design (Pending Phase 0)
- [ ] Analyze `Apfiltr.inf` / `Apfiltr.sys` / userspace stack for confirmed Dell touchpad hardware ID
- [ ] Analyze `CL_Audio.inf` / `CSLFDX64.sys` / `CSUFDX64.sys` / `.mps` presets / APO chain for confirmed Cirrus codec
- [ ] Analyze `DSDT`/`SSDT` ACPI tables and `Quickset64.msi` for the three dedicated buttons

### Phase 2: Linux Implementation & Ubuntu Validation (Pending Phase 1)
- [ ] Install Ubuntu on Dell Inspiron 13z 5323 (only after Phase 0 preservation is verified complete)
- [ ] Develop, build, package, and validate each subproject independently

## 3. Build Instructions

*(Linux kernel module / userspace build instructions and minimum supported kernel versions will be documented here once Phase 1 architecture designs are finalized.)*
