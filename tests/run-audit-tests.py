#!/usr/bin/env python3
"""
tests/run-audit-tests.py
Automated static analysis, security audit, configuration validation, and
sandboxed manifest/rollback integration test suite for the
Dell Inspiron 13z 5323 Linux Drivers repository.

Runs safely on the ASUS FX506HC development workstation (or any Linux/Windows host)
without touching host system files or hardware.
"""

import ast
import configparser
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MANIFEST_HELPER = os.path.join(REPO_ROOT, "scripts", "manifest_helper.py")

ACTIVE_PY_FILES = [
    "scripts/manifest_helper.py",
    "dedicated-buttons/src/dell5323-buttons-daemon.py",
    "dedicated-buttons/src/dell5323-button-config.py",
    "dedicated-buttons/src/dell5323-osd.py",
    "tests/run-audit-tests.py",
]

ACTIVE_SH_FILES = [
    "install-all.sh",
    "uninstall-all.sh",
    "scripts/lib-dell5323-installer.sh",
    "alps-touchpad/scripts/install.sh",
    "alps-touchpad/scripts/uninstall.sh",
    "alps-touchpad/scripts/probe-alps.sh",
    "maxxaudio/scripts/install.sh",
    "maxxaudio/scripts/uninstall.sh",
    "maxxaudio/scripts/probe-audio.sh",
    "maxxaudio/src/dell5323-audio-mode",
    "dedicated-buttons/scripts/install.sh",
    "dedicated-buttons/scripts/uninstall.sh",
    "dedicated-buttons/scripts/probe-buttons.sh",
    "dedicated-buttons/src/dell5323-run-button3",
    "diagnostics/probe-dell5323-linux.sh",
]

ACTIVE_UNIT_FILES = [
    "maxxaudio/configs/dell5323-maxxaudio.service",
    "dedicated-buttons/configs/dell5323-buttons.service",
    "dedicated-buttons/configs/dell5323-osd.service",
]

LF_REQUIRED_FILES = (
    ACTIVE_PY_FILES
    + ACTIVE_SH_FILES
    + ACTIVE_UNIT_FILES
    + [
        "alps-touchpad/configs/local-overrides.quirks",
        "alps-touchpad/configs/99-dell5323-touchpad.conf",
        "maxxaudio/configs/dell-5323-cs4213.fw",
        "maxxaudio/configs/dell-5323-cs4213.conf",
        "maxxaudio/configs/pipewire/dell5323-maxxaudio.conf",
        "dedicated-buttons/configs/90-dell5323-buttons.hwdb",
        "dedicated-buttons/configs/99-dell5323-buttons-input.rules",
        "dedicated-buttons/configs/dell5323-buttons.conf",
    ]
)

passed = 0
failed = 0


def check(name: str, condition: bool, detail: str = "") -> None:
    global passed, failed
    if condition:
        passed += 1
        print(f"  [PASS] {name}")
    else:
        failed += 1
        print(f"  [FAIL] {name}" + (f" :: {detail}" if detail else ""))


def read_text(rel: str) -> str:
    with open(os.path.join(REPO_ROOT, rel), "r", encoding="utf-8") as f:
        return f.read()


def read_bytes(rel: str) -> bytes:
    with open(os.path.join(REPO_ROOT, rel), "rb") as f:
        return f.read()


def test_line_endings() -> None:
    print("\n=== 1. Unix LF Line-Ending Verification ===")
    for rel in LF_REQUIRED_FILES:
        raw = read_bytes(rel)
        check(f"LF-only: {rel}", b"\r\n" not in raw, "Found CRLF line endings")


def test_python_ast_and_security() -> None:
    print("\n=== 2. Python Syntax & Security AST Checks ===")
    for rel in ACTIVE_PY_FILES:
        src = read_text(rel)
        try:
            tree = ast.parse(src, filename=rel)
            check(f"Python AST valid: {rel}", True)
        except SyntaxError as exc:
            check(f"Python AST valid: {rel}", False, str(exc))
            continue

        if rel.startswith("tests/"):
            continue

        has_shell_true = False
        has_eval_call = False
        for node in ast.walk(tree):
            if isinstance(node, ast.Call):
                if isinstance(node.func, ast.Name) and node.func.id == "eval":
                    has_eval_call = True
                for kw in node.keywords:
                    if kw.arg == "shell" and isinstance(kw.value, ast.Constant) and kw.value.value is True:
                        has_shell_true = True

        check(f"No shell=True: {rel}", not has_shell_true)
        check(f"No eval(): {rel}", not has_eval_call)
        check(f"No /tmp fallback: {rel}", '"/tmp"' not in src and "'/tmp'" not in src)


def test_bash_static_and_syntax() -> None:
    print("\n=== 3. Bash Static, Security & Syntax Checks ===")
    bash_bin = shutil.which("bash")
    if not bash_bin and os.path.isfile(r"C:\Program Files\Git\bin\bash.exe"):
        bash_bin = r"C:\Program Files\Git\bin\bash.exe"
    for rel in ACTIVE_SH_FILES:
        src = read_text(rel)
        code_only = "\n".join(
            line for line in src.splitlines() if not line.lstrip().startswith("#")
        )
        check(f"Shebang present: {rel}", src.startswith("#!/usr/bin/env bash\n"))
        if rel != "scripts/lib-dell5323-installer.sh":
            check(f"Strict mode (set -euo pipefail): {rel}", "set -euo pipefail" in code_only)
        check(f"No eval command: {rel}", re.search(r'(^|\s)eval\s', code_only, re.M) is None)
        check(f"No bash -c injection: {rel}", "bash -c" not in code_only)
        check(f"No /tmp fallback: {rel}", ":-/tmp}" not in code_only)

        if bash_bin:
            res = subprocess.run([bash_bin, "-n", os.path.join(REPO_ROOT, rel)], capture_output=True, text=True)
            check(f"bash -n syntax: {rel}", res.returncode == 0, res.stderr.strip())


def test_systemd_units() -> None:
    print("\n=== 4. Systemd User Unit Validation ===")
    for rel in ACTIVE_UNIT_FILES:
        cfg = configparser.ConfigParser(interpolation=None)
        cfg.read_string(read_text(rel))
        check(f"Valid INI sections: {rel}", all(s in cfg for s in ("Unit", "Service", "Install")))
        exec_start = cfg["Service"].get("ExecStart", "")
        check(f"Absolute ExecStart: {rel}", exec_start.startswith("/"))

    pw_unit = read_text("maxxaudio/configs/dell5323-maxxaudio.service")
    check("MaxxAudio service BindsTo=pipewire.service", "BindsTo=pipewire.service" in pw_unit)
    check("MaxxAudio service clears stale ctrl_id cache", "dell5323-maxxaudio.ctrl_id" in pw_unit)


def test_pipewire_and_gain_staging() -> None:
    print("\n=== 5. PipeWire Architecture & Audio Gain Staging Checks ===")
    pw_conf = read_text("maxxaudio/configs/pipewire/dell5323-maxxaudio.conf")
    check("Explicit client-only mode (core.daemon = false)", "core.daemon = false" in pw_conf)
    check("Explicit client name", 'core.name   = "dell5323-maxxaudio-client"' in pw_conf)
    check("Configured 1024/48000 buffer period", 'node.latency     = "1024/48000"' in pw_conf)
    check("Pinned to Dell CS4213 ALSA sink", 'target.object       = "alsa_output.pci-0000_00_1b.0.analog-stereo"' in pw_conf)

    expected_nodes = ["hpf", "bass", "eq1", "eq2", "eq3", "eq4", "eq5", "eq6", "eq7", "treb", "gain"]
    for n in expected_nodes:
        check(f"PipeWire filter node present: {n}", f"name = {n}" in pw_conf)

    # Verify conservative default gain budget across presets in dell5323-audio-mode
    cli = read_text("maxxaudio/src/dell5323-audio-mode")
    check("Configurable preamp command exists", "preamp)" in cli)
    check("Off bypass sets gain:Gain 0.0", '"gain:Gain" 0.0' in cli)
    check("Default MaxxSense makeup gain is <= 3.5 dB", 'compute_gain_db 3.0 "$preamp"' in cli)
    check("Default Voice makeup gain is <= 3.5 dB", 'compute_gain_db 3.5 "$preamp"' in cli)
    check("Music bass shelf conservative (<= 3.5 dB)", '\\"bass:Gain\\" 3.5' in cli)


def test_hardware_scoping_and_security() -> None:
    print("\n=== 6. Hardware Scoping & Security Policy Checks ===")
    quirks = read_text("alps-touchpad/configs/local-overrides.quirks")
    check("Touchpad quirk DMI-scoped to Inspiron 5323", "MatchDMIModalias=dmi:*svnDell*Inc.*:pnInspiron*5323*" in quirks)
    check("Touchpad physical size 79x42", "AttrSizeHint=79x42" in quirks)
    check("Touchpad light pressure 8:5", "AttrPressureRange=8:5" in quirks)

    hwdb = read_text("dedicated-buttons/configs/90-dell5323-buttons.hwdb")
    check("hwdb DMI-scoped to Inspiron 5323", "svnDell*:pnInspiron*5323*" in hwdb)
    check("hwdb uses !prog3 force_release for missing break scancode", "KEYBOARD_KEY_60=!prog3" in hwdb)

    udev = read_text("dedicated-buttons/configs/99-dell5323-buttons-input.rules")
    check("udev uaccess NEVER exposes AT Translated Set 2 keyboard", "AT Translated" not in udev)
    check("udev uaccess scoped to Quickstart & Dell WMI", "Quickstart Button 1" in udev and "Dell WMI hotkeys" in udev)

    fw = read_text("maxxaudio/configs/dell-5323-cs4213.fw")
    check("CS4213 firmware targets exact codec 0x10134213 0x1028055b", "0x10134213 0x1028055b 0" in fw)


def test_manifest_backup_and_rollback() -> None:
    print("\n=== 7. Sandboxed Manifest Backup, Idempotency & Rollback Integration Test ===")
    with tempfile.TemporaryDirectory(prefix="dell5323-audit-test-") as tmp:
        state_dir = os.path.join(tmp, "state")
        fake_root = os.path.join(tmp, "root")
        os.makedirs(fake_root, exist_ok=True)
        env = os.environ.copy()
        env["DELL5323_STATE_DIR"] = state_dir

        def run_m(*args: str) -> subprocess.CompletedProcess:
            return subprocess.run(
                [sys.executable, MANIFEST_HELPER, *args],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )

        # Pre-existing user file
        existing_file = os.path.join(fake_root, "existing.conf")
        with open(existing_file, "w", encoding="utf-8") as f:
            f.write("ORIGINAL_USER_CONTENT\n")

        # Newly created files (one exclusive to audio, one shared between audio & buttons)
        audio_only = os.path.join(fake_root, "audio-only.conf")
        shared_osd = os.path.join(fake_root, "dell5323-osd")

        check("Manifest init succeeds", run_m("init").returncode == 0)
        check("Record pre-existing file", run_m("record-file", "audio", existing_file, "0").returncode == 0)
        with open(existing_file, "w", encoding="utf-8") as f:
            f.write("MODIFIED_BY_INSTALL_V1\n")

        check("Record new audio file", run_m("record-file", "audio", audio_only, "0").returncode == 0)
        with open(audio_only, "w", encoding="utf-8") as f:
            f.write("AUDIO_DATA\n")

        check("Record shared OSD under audio", run_m("record-file", "audio", shared_osd, "0").returncode == 0)
        with open(shared_osd, "w", encoding="utf-8") as f:
            f.write("OSD_BIN\n")

        check("Record shared OSD under buttons", run_m("record-file", "buttons", shared_osd, "0").returncode == 0)
        check("Record gsetting original", run_m("record-gsetting", "touchpad", "alice", "org.gnome.touchpad", "tap-to-click", "false").returncode == 0)
        check("Record keybinding", run_m("record-keybinding", "buttons", "alice", "/custom/dell5323-button3/").returncode == 0)
        check("Record group (not prior member)", run_m("record-group", "buttons", "alice", "systemd-journal", "0").returncode == 0)
        check("Record shared service under audio & buttons",
              run_m("record-service", "audio", "alice", "dell5323-osd.service").returncode == 0
              and run_m("record-service", "buttons", "alice", "dell5323-osd.service").returncode == 0)
        run_m("mark-component", "audio", "2026-12-25T13:00:00Z")
        run_m("mark-component", "buttons", "2026-12-25T13:00:00Z")
        run_m("mark-component", "touchpad", "2026-12-25T13:00:00Z")

        # Idempotency test: re-installing audio MUST NOT overwrite the original backup or gsetting!
        with open(existing_file, "w", encoding="utf-8") as f:
            f.write("MODIFIED_BY_INSTALL_V2\n")
        check("Idempotent re-record existing file", run_m("record-file", "audio", existing_file, "0").returncode == 0)
        check("Idempotent re-record gsetting", run_m("record-gsetting", "touchpad", "alice", "org.gnome.touchpad", "tap-to-click", "true").returncode == 0)

        # Partial rollback: uninstall audio ONLY -> existing_file restored, audio_only deleted, shared_osd KEPT!
        plan_audio = json.loads(run_m("plan-rollback", "audio").stdout)
        check("Partial rollback keeps shared service while buttons still installed", len(plan_audio["services_to_disable"]) == 0)
        check("Execute audio rollback", run_m("restore-files", "audio").returncode == 0)
        with open(existing_file, "r", encoding="utf-8") as f:
            restored_text = f.read()
        check("Original pre-existing file restored exactly (survived idempotent reinstall)", restored_text == "ORIGINAL_USER_CONTENT\n", repr(restored_text))
        check("Audio-only file removed", not os.path.exists(audio_only))
        check("Shared OSD preserved while buttons still installed", os.path.exists(shared_osd))

        # Rollback buttons -> shared_osd deleted, keybinding & group planned for removal
        plan_btn = json.loads(run_m("plan-rollback", "buttons").stdout)
        check("Buttons rollback plans GNOME keybinding removal", len(plan_btn["keybindings_to_remove"]) == 1)
        check("Buttons rollback plans systemd-journal removal (was_member=0)", len(plan_btn["groups_to_remove"]) == 1)
        check("Buttons rollback disables shared OSD service (refcount -> 0)", len(plan_btn["services_to_disable"]) == 1)
        check("Execute buttons rollback", run_m("restore-files", "buttons").returncode == 0)
        check("Shared OSD removed when last component uninstalled", not os.path.exists(shared_osd))

        # Rollback touchpad -> original gsetting 'false' preserved (not overwritten by reinstall 'true')
        plan_tp = json.loads(run_m("plan-rollback", "touchpad").stdout)
        check("Touchpad rollback restores original gsetting 'false'",
              len(plan_tp["gsettings_to_restore"]) == 1 and plan_tp["gsettings_to_restore"][0]["orig_value"] == "false")
        check("Execute touchpad rollback", run_m("restore-files", "touchpad").returncode == 0)
        check("Manifest cleaned up after full rollback", not os.path.exists(os.path.join(state_dir, "manifest.json")))


def main() -> int:
    print("================================================================")
    print("Dell Inspiron 13z 5323 Linux Drivers — Automated Audit Suite")
    print("================================================================")
    test_line_endings()
    test_python_ast_and_security()
    test_bash_static_and_syntax()
    test_systemd_units()
    test_pipewire_and_gain_staging()
    test_hardware_scoping_and_security()
    test_manifest_backup_and_rollback()

    print("\n================================================================")
    print(f"Summary: {passed} passed, {failed} failed")
    print("================================================================")
    return 0 if failed == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
