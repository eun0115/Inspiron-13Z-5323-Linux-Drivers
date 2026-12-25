#!/usr/bin/env bash
# lib-dell5323-installer.sh
# Shared preflight, hardware guard, idempotent backup/manifest, and exact rollback
# helpers for all Dell Inspiron 13z 5323 Linux Driver installers & uninstallers.

DELL5323_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DELL5323_MANIFEST_HELPER="$DELL5323_LIB_DIR/manifest_helper.py"
export DELL5323_STATE_DIR="${DELL5323_STATE_DIR:-/var/lib/dell5323-drivers}"

dell5323_require_root() {
    if [ "$(id -u)" -ne 0 ]; then
        echo "ERROR: Please run with sudo: sudo bash $0" >&2
        exit 1
    fi
}

dell5323_check_platform() {
    if [ ! -d /run/systemd/system ]; then
        echo "ERROR: systemd is required (not detected at /run/systemd/system)." >&2
        echo "       Unsupported init system; aborting without making changes." >&2
        exit 1
    fi
    if ! command -v python3 >/dev/null 2>&1; then
        echo "ERROR: python3 is required for installation manifest and button tools." >&2
        exit 1
    fi
}

dell5323_check_hardware() {
    local sys_vendor prod_name
    sys_vendor="$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null || echo unknown)"
    prod_name="$(cat /sys/class/dmi/id/product_name 2>/dev/null || echo unknown)"
    echo "Detected hardware: ${sys_vendor} / ${prod_name}"
    if [[ "$prod_name" != *"5323"* && "${FORCE_INSTALL:-0}" != "1" ]]; then
        echo "ERROR: Hardware guard triggered — this installer targets Dell Inspiron 13z 5323 only." >&2
        echo "       Set FORCE_INSTALL=1 only if intentionally testing on another machine." >&2
        exit 1
    fi
}

dell5323_check_deps() {
    local req_csv="$1"
    local opt_csv="${2:-}"
    local missing=()
    local cmd

    IFS=',' read -ra req_arr <<< "$req_csv"
    for cmd in "${req_arr[@]}"; do
        [ -z "$cmd" ] && continue
        if ! command -v "$cmd" >/dev/null 2>&1; then
            missing+=("$cmd")
        fi
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        echo "ERROR: Missing required command(s): ${missing[*]}" >&2
        exit 1
    fi

    if [ -n "$opt_csv" ]; then
        IFS=',' read -ra opt_arr <<< "$opt_csv"
        for cmd in "${opt_arr[@]}"; do
            [ -z "$cmd" ] && continue
            if ! command -v "$cmd" >/dev/null 2>&1; then
                echo "[INFO] Optional tool not found: $cmd (fallback will be used)"
            fi
        done
    fi
}

dell5323_manifest() {
    python3 "$DELL5323_MANIFEST_HELPER" "$@"
}

dell5323_install_file() {
    local comp="$1" mode="$2" src="$3" dst="$4"
    dell5323_manifest record-file "$comp" "$dst" 0
    install -D -m "$mode" "$src" "$dst"
}

dell5323_install_managed_block() {
    local comp="$1" dst="$2" begin_marker="$3" end_marker="$4" src="$5"
    dell5323_manifest record-file "$comp" "$dst" 1
    mkdir -p "$(dirname "$dst")"
    if [ -f "$dst" ]; then
        awk -v b="$begin_marker" -v e="$end_marker" '
            $0 == b { skip=1; next }
            $0 == e { skip=0; next }
            !skip { print }
        ' "$dst" > "${dst}.dell5323.tmp"
        mv "${dst}.dell5323.tmp" "$dst"
    else
        : > "$dst"
    fi
    {
        printf '%s\n' "$begin_marker"
        cat "$src"
        printf '%s\n' "$end_marker"
    } >> "$dst"
    chmod 0644 "$dst"
}

dell5323_user_bus_available() {
    local user="$1"
    [ -n "$user" ] || return 1
    local uid
    uid="$(id -u "$user" 2>/dev/null || true)"
    [ -n "$uid" ] && [ -S "/run/user/$uid/bus" ]
}

dell5323_run_as_user() {
    local user="$1"
    shift
    local uid
    uid="$(id -u "$user")"
    sudo -u "$user" \
        XDG_RUNTIME_DIR="/run/user/$uid" \
        DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$uid/bus" \
        "$@"
}

dell5323_set_gsetting() {
    local comp="$1" user="$2" schema="$3" key="$4" value="$5"
    if ! dell5323_user_bus_available "$user" || ! command -v gsettings >/dev/null 2>&1; then
        return 0
    fi
    local orig
    orig="$(dell5323_run_as_user "$user" gsettings get "$schema" "$key" 2>/dev/null || true)"
    if [ -n "$orig" ]; then
        dell5323_manifest record-gsetting "$comp" "$user" "$schema" "$key" "$orig"
    fi
    dell5323_run_as_user "$user" gsettings set "$schema" "$key" "$value" || true
}

dell5323_register_gnome_keybinding() {
    local comp="$1" user="$2" slot="$3" name="$4" cmd="$5" binding="$6"
    if ! dell5323_user_bus_available "$user" || ! command -v gsettings >/dev/null 2>&1; then
        return 0
    fi
    dell5323_manifest record-keybinding "$comp" "$user" "$slot"
    dell5323_run_as_user "$user" python3 - "$slot" "$name" "$cmd" "$binding" <<'PYEOF'
import ast, subprocess, sys
slot, name, cmd, binding = sys.argv[1:5]
BASE = "org.gnome.settings-daemon.plugins.media-keys"
SCHEMA = f"{BASE}.custom-keybinding:{slot}"

cur = subprocess.check_output(["gsettings", "get", BASE, "custom-keybindings"], text=True).strip()
if cur.startswith("@as "):
    cur = cur[4:].strip()
try:
    slots = list(ast.literal_eval(cur)) if cur else []
except Exception:
    slots = []

if slot not in slots:
    slots.append(slot)
    val = "[" + ", ".join(repr(s) for s in slots) + "]"
    subprocess.run(["gsettings", "set", BASE, "custom-keybindings", val], check=False)

subprocess.run(["gsettings", "set", SCHEMA, "name", name], check=False)
subprocess.run(["gsettings", "set", SCHEMA, "command", cmd], check=False)
subprocess.run(["gsettings", "set", SCHEMA, "binding", binding], check=False)
PYEOF
}

dell5323_add_user_group() {
    local comp="$1" user="$2" group="$3"
    if [ -z "$user" ] || ! getent group "$group" >/dev/null 2>&1; then
        return 0
    fi
    local was_member=0
    if id -nG "$user" 2>/dev/null | tr ' ' '\n' | grep -qx "$group"; then
        was_member=1
    fi
    dell5323_manifest record-group "$comp" "$user" "$group" "$was_member"
    if [ "$was_member" -eq 0 ]; then
        usermod -aG "$group" "$user"
        echo "[OK] Added $user to group '$group' (recorded in manifest for exact rollback)"
    fi
}

dell5323_enable_user_service() {
    local comp="$1" user="$2" unit="$3"
    if ! dell5323_user_bus_available "$user"; then
        return 0
    fi
    dell5323_manifest record-service "$comp" "$user" "$unit"
    dell5323_run_as_user "$user" systemctl --user daemon-reload || true
    dell5323_run_as_user "$user" systemctl --user enable "$unit" || true
    dell5323_run_as_user "$user" systemctl --user restart "$unit" || true
}

dell5323_rollback_component() {
    local comp="$1"
    local plan_json
    plan_json="$(dell5323_manifest plan-rollback "$comp")"

    # 1. Disable & stop user services no longer needed by any remaining component
    python3 - "$plan_json" <<'PYEOF' | while IFS='|' read -r user unit; do
import json, sys
p = json.loads(sys.argv[1])
for s in p.get("services_to_disable", []):
    print(f"{s['user']}|{s['unit']}")
PYEOF
        [ -z "$user" ] && continue
        if dell5323_user_bus_available "$user"; then
            dell5323_run_as_user "$user" systemctl --user disable --now "$unit" 2>/dev/null || true
            echo "[OK] Disabled & stopped user service: $unit ($user)"
        fi
    done

    # 2. Remove GNOME custom keybindings registered by this component
    python3 - "$plan_json" <<'PYEOF' | while IFS='|' read -r user slot; do
import json, sys
p = json.loads(sys.argv[1])
for k in p.get("keybindings_to_remove", []):
    print(f"{k['user']}|{k['slot']}")
PYEOF
        [ -z "$user" ] && continue
        if dell5323_user_bus_available "$user" && command -v gsettings >/dev/null 2>&1; then
            dell5323_run_as_user "$user" python3 - "$slot" <<'PYINNER'
import ast, subprocess, sys
slot = sys.argv[1]
BASE = "org.gnome.settings-daemon.plugins.media-keys"
SCHEMA = f"{BASE}.custom-keybinding:{slot}"
cur = subprocess.check_output(["gsettings", "get", BASE, "custom-keybindings"], text=True).strip()
if cur.startswith("@as "):
    cur = cur[4:].strip()
try:
    slots = list(ast.literal_eval(cur)) if cur else []
except Exception:
    slots = []
new_slots = [s for s in slots if s != slot]
val = "@as []" if not new_slots else "[" + ", ".join(repr(s) for s in new_slots) + "]"
subprocess.run(["gsettings", "set", BASE, "custom-keybindings", val], check=False)
subprocess.run(["gsettings", "reset-recursively", SCHEMA], check=False)
PYINNER
            echo "[OK] Removed GNOME custom keybinding: $slot ($user)"
        fi
    done

    # 3. Restore original GNOME gsettings values
    python3 - "$plan_json" <<'PYEOF' | while IFS='|' read -r user schema key orig; do
import json, sys
p = json.loads(sys.argv[1])
for g in p.get("gsettings_to_restore", []):
    print(f"{g['user']}|{g['schema']}|{g['key']}|{g['orig_value']}")
PYEOF
        [ -z "$user" ] && continue
        if dell5323_user_bus_available "$user" && command -v gsettings >/dev/null 2>&1; then
            dell5323_run_as_user "$user" gsettings set "$schema" "$key" "$orig" 2>/dev/null || true
            echo "[OK] Restored gsetting $schema $key -> $orig ($user)"
        fi
    done

    # 4. Revert group memberships ONLY if user was NOT previously a member
    python3 - "$plan_json" <<'PYEOF' | while IFS='|' read -r user group; do
import json, sys
p = json.loads(sys.argv[1])
for g in p.get("groups_to_remove", []):
    print(f"{g['user']}|{g['group']}")
PYEOF
        [ -z "$user" ] && continue
        if command -v gpasswd >/dev/null 2>&1; then
            gpasswd -d "$user" "$group" >/dev/null 2>&1 || true
            echo "[OK] Removed $user from group '$group' (was added by installer)"
        fi
    done

    # 5. Restore original files or delete newly created files & update manifest
    dell5323_manifest restore-files "$comp"
}
