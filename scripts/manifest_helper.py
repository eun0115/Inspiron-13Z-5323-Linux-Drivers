#!/usr/bin/env python3
"""
manifest_helper.py
Centralized installation manifest, original-file backup, and exact rollback engine
for the Dell Inspiron 13z 5323 Linux Drivers repository.

State directory (default: /var/lib/dell5323-drivers, overridable via DELL5323_STATE_DIR):
  - manifest.json : atomic JSON ledger of installed components, files, backups,
                    GNOME gsettings, custom keybindings, group changes, and user services
  - backups/      : 0700 directory preserving pre-existing files with original mode/uid/gid

Zero third-party dependencies (Python 3 standard library only).
"""

import hashlib
import json
import os
import shutil
import stat
import sys
import tempfile

STATE_DIR = os.environ.get("DELL5323_STATE_DIR", "/var/lib/dell5323-drivers")
MANIFEST_PATH = os.path.join(STATE_DIR, "manifest.json")
BACKUP_DIR = os.path.join(STATE_DIR, "backups")

EMPTY_MANIFEST = {
    "version": 1,
    "components": {},
    "files": {},
    "gsettings": {},
    "gnome_keybindings": {},
    "groups": {},
    "user_services": {},
}


def load_manifest() -> dict:
    if os.path.isfile(MANIFEST_PATH):
        with open(MANIFEST_PATH, "r", encoding="utf-8") as f:
            data = json.load(f)
        for key, default in EMPTY_MANIFEST.items():
            if key not in data:
                data[key] = default.copy() if isinstance(default, dict) else default
        return data
    return json.loads(json.dumps(EMPTY_MANIFEST))


def save_manifest(data: dict) -> None:
    os.makedirs(STATE_DIR, mode=0o755, exist_ok=True)
    os.makedirs(BACKUP_DIR, mode=0o700, exist_ok=True)
    try:
        os.chmod(BACKUP_DIR, 0o700)
    except OSError:
        pass
    fd, tmp_path = tempfile.mkstemp(prefix=".manifest.", suffix=".tmp", dir=STATE_DIR)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, sort_keys=True)
            f.write("\n")
        os.chmod(tmp_path, 0o644)
        os.replace(tmp_path, MANIFEST_PATH)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass
        raise


def backup_name_for(path: str) -> str:
    digest = hashlib.sha256(path.encode("utf-8")).hexdigest()[:24]
    base = os.path.basename(path).replace("/", "_")
    return f"{digest}_{base}.bak"


def cmd_init(_args: list) -> int:
    data = load_manifest()
    save_manifest(data)
    return 0


def cmd_mark_component(args: list) -> int:
    comp, timestamp = args[0], args[1]
    data = load_manifest()
    data["components"][comp] = {"installed_at": timestamp}
    save_manifest(data)
    return 0


def cmd_record_file(args: list) -> int:
    """
    Record a target file in the manifest BEFORE modifying/installing it.
    Idempotent: if already tracked in manifest["files"], only appends component
    reference without clobbering the original pre-install backup!
    Usage: record-file <component> <dst_path> [managed_block:0|1]
    """
    comp = args[0]
    dst = os.path.abspath(args[1])
    managed_block = len(args) >= 3 and args[2] == "1"

    data = load_manifest()
    files = data["files"]

    if dst in files:
        comps = files[dst].setdefault("components", [])
        if comp not in comps:
            comps.append(comp)
        if managed_block:
            files[dst]["managed_block"] = True
        save_manifest(data)
        return 0

    entry = {
        "components": [comp],
        "managed_block": managed_block,
        "existed": False,
        "is_symlink": False,
        "symlink_target": None,
        "orig_mode": None,
        "orig_uid": None,
        "orig_gid": None,
        "backup_path": None,
    }

    if os.path.lexists(dst):
        st = os.lstat(dst)
        entry["existed"] = True
        entry["orig_uid"] = st.st_uid
        entry["orig_gid"] = st.st_gid
        if stat.S_ISLNK(st.st_mode):
            entry["is_symlink"] = True
            entry["symlink_target"] = os.readlink(dst)
        elif stat.S_ISREG(st.st_mode):
            entry["orig_mode"] = stat.S_IMODE(st.st_mode)
            os.makedirs(BACKUP_DIR, mode=0o700, exist_ok=True)
            bpath = os.path.join(BACKUP_DIR, backup_name_for(dst))
            shutil.copy2(dst, bpath)
            os.chmod(bpath, 0o600)
            entry["backup_path"] = bpath

    files[dst] = entry
    save_manifest(data)
    return 0


def cmd_record_gsetting(args: list) -> int:
    """
    Record a user's original GNOME gsettings value (first-install only).
    Usage: record-gsetting <component> <user> <schema> <key> <orig_value>
    """
    comp, user, schema, key, orig_val = args[0], args[1], args[2], args[3], args[4]
    data = load_manifest()
    gid = f"{user}::{schema}::{key}"
    if gid not in data["gsettings"]:
        data["gsettings"][gid] = {
            "component": comp,
            "user": user,
            "schema": schema,
            "key": key,
            "orig_value": orig_val,
        }
        save_manifest(data)
    return 0


def cmd_record_keybinding(args: list) -> int:
    """
    Record a registered GNOME custom keybinding slot.
    Usage: record-keybinding <component> <user> <slot>
    """
    comp, user, slot = args[0], args[1], args[2]
    data = load_manifest()
    kid = f"{user}::{slot}"
    data["gnome_keybindings"][kid] = {
        "component": comp,
        "user": user,
        "slot": slot,
    }
    save_manifest(data)
    return 0


def cmd_record_group(args: list) -> int:
    """
    Record whether user was already a member of <group> prior to installation.
    Usage: record-group <component> <user> <group> <was_member:0|1>
    """
    comp, user, group, was_member = args[0], args[1], args[2], args[3] == "1"
    data = load_manifest()
    gid = f"{user}::{group}"
    if gid not in data["groups"]:
        data["groups"][gid] = {
            "components": [comp],
            "user": user,
            "group": group,
            "was_member": was_member,
        }
    else:
        comps = data["groups"][gid].setdefault("components", [])
        if comp not in comps:
            comps.append(comp)
    save_manifest(data)
    return 0


def cmd_record_service(args: list) -> int:
    """
    Record an enabled systemd user unit (reference-counted across components).
    Usage: record-service <component> <user> <unit>
    """
    comp, user, unit = args[0], args[1], args[2]
    data = load_manifest()
    sid = f"{user}::{unit}"
    if sid not in data["user_services"]:
        data["user_services"][sid] = {
            "components": [comp],
            "user": user,
            "unit": unit,
        }
    else:
        comps = data["user_services"][sid].setdefault("components", [])
        if comp not in comps:
            comps.append(comp)
    save_manifest(data)
    return 0


def cmd_plan_rollback(args: list) -> int:
    """
    Compute everything that should be reverted when uninstalling <component>,
    printing a JSON plan to stdout (does NOT mutate disk or manifest yet).
    """
    comp = args[0]
    data = load_manifest()

    plan = {
        "has_manifest": os.path.isfile(MANIFEST_PATH),
        "component_present": comp in data["components"],
        "files_to_restore": [],
        "files_to_remove": [],
        "gsettings_to_restore": [],
        "keybindings_to_remove": [],
        "groups_to_remove": [],
        "services_to_disable": [],
    }

    for dst, entry in data["files"].items():
        comps = entry.get("components", [])
        if comp in comps and len(comps) == 1:
            if entry.get("existed"):
                plan["files_to_restore"].append({"path": dst, **entry})
            else:
                plan["files_to_remove"].append(dst)

    for _gid, entry in data["gsettings"].items():
        if entry.get("component") == comp:
            plan["gsettings_to_restore"].append(entry)

    for _kid, entry in data["gnome_keybindings"].items():
        if entry.get("component") == comp:
            plan["keybindings_to_remove"].append(entry)

    for _gid, entry in data["groups"].items():
        comps = entry.get("components", [])
        if comp in comps and len(comps) == 1 and not entry.get("was_member", True):
            plan["groups_to_remove"].append(entry)

    for _sid, entry in data["user_services"].items():
        comps = entry.get("components", [])
        if comp in comps and len(comps) == 1:
            plan["services_to_disable"].append(entry)

    print(json.dumps(plan, indent=2))
    return 0


def cmd_restore_files(args: list) -> int:
    """
    Execute file restoration & deletion for <component> and update manifest references.
    Removes the state directory once all components have been uninstalled.
    """
    comp = args[0]
    if not os.path.isfile(MANIFEST_PATH):
        return 0
    data = load_manifest()

    # 1. Process files
    for dst in list(data["files"].keys()):
        entry = data["files"][dst]
        comps = entry.get("components", [])
        if comp not in comps:
            continue
        comps.remove(comp)
        if comps:
            continue

        # Last component referencing this path -> restore or delete
        if entry.get("existed"):
            if entry.get("is_symlink") and entry.get("symlink_target") is not None:
                if os.path.lexists(dst):
                    os.unlink(dst)
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                os.symlink(entry["symlink_target"], dst)
                print(f"[RESTORED] Symlink {dst} -> {entry['symlink_target']}")
            elif entry.get("backup_path") and os.path.isfile(entry["backup_path"]):
                os.makedirs(os.path.dirname(dst), exist_ok=True)
                shutil.copy2(entry["backup_path"], dst)
                if entry.get("orig_mode") is not None:
                    os.chmod(dst, entry["orig_mode"])
                if hasattr(os, "chown") and entry.get("orig_uid") is not None and entry.get("orig_gid") is not None:
                    try:
                        os.chown(dst, entry["orig_uid"], entry["orig_gid"])
                    except PermissionError:
                        pass
                try:
                    os.unlink(entry["backup_path"])
                except OSError:
                    pass
                print(f"[RESTORED] Original file {dst}")
        else:
            if os.path.lexists(dst):
                try:
                    os.unlink(dst)
                    print(f"[REMOVED]  {dst}")
                except OSError as exc:
                    print(f"[WARN] Could not remove {dst}: {exc}", file=sys.stderr)

        del data["files"][dst]

    # 2. Drop component references from gsettings, keybindings, groups, services
    for gid in [k for k, v in data["gsettings"].items() if v.get("component") == comp]:
        del data["gsettings"][gid]

    for kid in [k for k, v in data["gnome_keybindings"].items() if v.get("component") == comp]:
        del data["gnome_keybindings"][kid]

    for gid in list(data["groups"].keys()):
        comps = data["groups"][gid].get("components", [])
        if comp in comps:
            comps.remove(comp)
        if not comps:
            del data["groups"][gid]

    for sid in list(data["user_services"].keys()):
        comps = data["user_services"][sid].get("components", [])
        if comp in comps:
            comps.remove(comp)
        if not comps:
            del data["user_services"][sid]

    data["components"].pop(comp, None)

    if not data["components"] and not data["files"]:
        for p in (MANIFEST_PATH,):
            try:
                os.unlink(p)
            except OSError:
                pass
        try:
            if os.path.isdir(BACKUP_DIR) and not os.listdir(BACKUP_DIR):
                os.rmdir(BACKUP_DIR)
            if os.path.isdir(STATE_DIR) and not os.listdir(STATE_DIR):
                os.rmdir(STATE_DIR)
        except OSError:
            pass
    else:
        save_manifest(data)
    return 0


def cmd_status(_args: list) -> int:
    if not os.path.isfile(MANIFEST_PATH):
        print("No Dell 5323 installation manifest found.")
        return 0
    data = load_manifest()
    print(f"Manifest: {MANIFEST_PATH}")
    print(f"Installed components: {', '.join(sorted(data['components'].keys())) or '(none)'}")
    print(f"Tracked files       : {len(data['files'])}")
    print(f"Saved gsettings     : {len(data['gsettings'])}")
    print(f"GNOME keybindings   : {len(data['gnome_keybindings'])}")
    print(f"Tracked groups      : {len(data['groups'])}")
    print(f"User services       : {len(data['user_services'])}")
    return 0


COMMANDS = {
    "init": (0, cmd_init),
    "mark-component": (2, cmd_mark_component),
    "record-file": (2, cmd_record_file),
    "record-gsetting": (5, cmd_record_gsetting),
    "record-keybinding": (3, cmd_record_keybinding),
    "record-group": (4, cmd_record_group),
    "record-service": (3, cmd_record_service),
    "plan-rollback": (1, cmd_plan_rollback),
    "restore-files": (1, cmd_restore_files),
    "status": (0, cmd_status),
}


def main() -> int:
    if len(sys.argv) < 2 or sys.argv[1] not in COMMANDS:
        print(f"Usage: {sys.argv[0]} {{{'|'.join(COMMANDS.keys())}}} [args...]", file=sys.stderr)
        return 2
    cmd = sys.argv[1]
    min_args, fn = COMMANDS[cmd]
    rest = sys.argv[2:]
    if len(rest) < min_args:
        print(f"ERROR: '{cmd}' requires at least {min_args} argument(s).", file=sys.stderr)
        return 2
    return fn(rest)


if __name__ == "__main__":
    sys.exit(main())
