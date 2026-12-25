#!/usr/bin/env python3
"""
dell5323-buttons-daemon.py
Zero-DKMS, Secure-Boot-safe userspace button handler for the Dell Inspiron 13z 5323.

Hardware mapping verified from Ubuntu 26.04 (Kernel 7.0.0-56-generic) live probe:
  - Button 1 (Settings / QuickSet mapper):
      Upstream "Quickstart Button 1" (ACPI PNP0C32:00, KEY_UNKNOWN=240)
      -> Opens dell5323-button-config (GTK3 GUI to remap Button 3)
  - Button 2 (MaxxAudio icon):
      Dell WMI event 0x0000 / 0xe02a (press) + 0xe02b (release)
      -> Supports BOTH native KEY_PROG2 (when upstream dell-wmi patch is present)
         AND Secure-Boot-safe journalctl -k watcher for 'code 0xe02a pressed'
      -> Runs dell5323-audio-mode cycle
  - Button 3 (Instant Launch / Mic Mute):
      PS/2 atkbd scancode 0x60 mapped to KEY_PROG3 (XF86Launch3) via udev hwdb
      -> Handled by desktop shortcut running dell5323-run-button3 (no root keyboard sniffer!)
"""

import configparser
import glob
import os
import select
import shutil
import signal
import struct
import subprocess
import sys
import threading
import time

EVENT_FMT = "llHHi"
EVENT_SIZE = struct.calcsize(EVENT_FMT)
EV_KEY = 0x01

KEY_PROG1 = 148
KEY_PROG2 = 149
KEY_UNKNOWN = 240

TARGET_DEVICES = (
    "Quickstart Button 1",
    "Quickstart Button 2",
    "Dell WMI hotkeys",
)

DEFAULT_CONFIG_PATH = os.path.expanduser("~/.config/dell5323-buttons.conf")
SYSTEM_CONFIG_PATH = "/etc/dell5323-buttons.conf"


def desktop_env() -> dict:
    """Ensure GUI apps & notifications inherit active Wayland/X11/D-Bus vars (cached)."""
    needed = ("DISPLAY", "WAYLAND_DISPLAY", "DBUS_SESSION_BUS_ADDRESS", "XDG_CURRENT_DESKTOP")
    if os.environ.get("WAYLAND_DISPLAY") and os.environ.get("DBUS_SESSION_BUS_ADDRESS"):
        return os.environ
    if shutil.which("systemctl"):
        try:
            out = subprocess.check_output(
                ["systemctl", "--user", "show-environment"],
                text=True,
                stderr=subprocess.DEVNULL,
                timeout=1.0,
            )
            for line in out.splitlines():
                if "=" in line:
                    k, v = line.split("=", 1)
                    if k in needed and v and not os.environ.get(k):
                        os.environ[k] = v
        except (OSError, subprocess.SubprocessError):
            pass
    return os.environ


def notify(title: str, body: str, icon: str = "preferences-system") -> None:
    if shutil.which("notify-send"):
        try:
            subprocess.Popen(
                [
                    "notify-send",
                    "-a", "Dell 5323 Buttons",
                    "-i", icon,
                    "-t", "900",
                    "-h", "boolean:transient:true",
                    "-h", "string:x-canonical-private-synchronous:dell5323-buttons",
                    title,
                    body,
                ],
                env=desktop_env(),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            pass


def action_open_button3_config() -> None:
    cli = shutil.which("dell5323-button-config")
    if cli:
        subprocess.Popen([cli], env=desktop_env(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        notify("Dell Instant Launch", "dell5323-button-config not found.")


def action_cycle_maxxaudio() -> None:
    cli = shutil.which("dell5323-audio-mode")
    if cli:
        subprocess.Popen([cli, "cycle"], env=desktop_env(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        notify("Dell MaxxAudio Button", "Install Project B (dell5323-audio-mode) to switch audio modes.")


def action_run_button3() -> None:
    cli = shutil.which("dell5323-run-button3")
    if cli:
        subprocess.Popen([cli], env=desktop_env(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def load_config() -> dict:
    mapping = {
        "KEY_PROG1": "open-button3-config",
        "KEY_PROG2": "cycle-maxxaudio",
        "KEY_PROG3": "toggle-mic-mute",
    }
    cfg = configparser.ConfigParser()
    for path in (SYSTEM_CONFIG_PATH, DEFAULT_CONFIG_PATH):
        if os.path.isfile(path):
            cfg.read(path)
            if "buttons" in cfg:
                for k, v in cfg["buttons"].items():
                    mapping[k.upper()] = v.strip()
    return mapping


def dispatch(action_spec: str) -> None:
    if not action_spec or action_spec.lower() == "none":
        return
    if action_spec == "open-button3-config":
        action_open_button3_config()
    elif action_spec == "cycle-maxxaudio":
        action_cycle_maxxaudio()
    elif action_spec in ("toggle-mic-mute", "toggle-speaker-mute"):
        action_run_button3()
    elif action_spec == "open-settings":
        for cmd in ("gnome-control-center", "systemsettings", "xfce4-settings-manager"):
            if shutil.which(cmd):
                subprocess.Popen([cmd], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                return
    else:
        subprocess.Popen(action_spec, shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def discover_event_devices() -> dict:
    fds = {}
    for ev_path in sorted(glob.glob("/dev/input/event*")):
        ev_name = os.path.basename(ev_path)
        name_sysfs = f"/sys/class/input/{ev_name}/device/name"
        try:
            with open(name_sysfs, "r", encoding="utf-8", errors="ignore") as f:
                dev_name = f.read().strip()
        except OSError:
            continue

        if any(sub == dev_name for sub in TARGET_DEVICES):
            try:
                fd = os.open(ev_path, os.O_RDONLY | os.O_NONBLOCK)
                fds[fd] = (ev_path, dev_name)
                print(f"[INFO] Listening on {ev_path}: {dev_name}", flush=True)
            except PermissionError:
                print(f"[WARN] Permission denied on {ev_path} ({dev_name}); check udev uaccess rule.", file=sys.stderr, flush=True)
            except OSError as exc:
                print(f"[WARN] Could not open {ev_path}: {exc}", file=sys.stderr, flush=True)
    return fds


def start_wmi_kmsg_watcher(stop_event: threading.Event, debounce_lock: threading.Lock, last_trigger: dict) -> None:
    """
    Secure-Boot-safe watcher for Button 2 (MaxxAudio) on stock kernels where
    dell_wmi logs 'Unknown key with type 0x0000 and code 0xe02a pressed'.
    """
    if not shutil.which("journalctl"):
        print("[WARN] journalctl unavailable; Button 2 requires patched dell-wmi.", file=sys.stderr, flush=True)
        return

    try:
        proc = subprocess.Popen(
            ["journalctl", "-k", "-n", "0", "-f", "-o", "cat"],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            bufsize=1,
        )
    except OSError as exc:
        print(f"[WARN] Could not start journalctl watcher: {exc}", file=sys.stderr, flush=True)
        return

    print("[INFO] Watching kernel journal for Dell WMI Button 2 (0xe02a)...", flush=True)
    try:
        assert proc.stdout is not None
        for line in proc.stdout:
            if stop_event.is_set():
                break
            if "dell_wmi" in line and "0xe02a" in line:
                with debounce_lock:
                    now = time.monotonic()
                    if now - last_trigger.get("KEY_PROG2", 0.0) < 0.18:
                        continue
                    last_trigger["KEY_PROG2"] = now
                mapping = load_config()
                act = mapping.get("KEY_PROG2", "cycle-maxxaudio")
                print(f"[EVENT] dell_wmi 0xe02a (Button 2 MaxxAudio) => {act}", flush=True)
                dispatch(act)
    finally:
        proc.terminate()


def main() -> int:
    stop_event = threading.Event()
    debounce_lock = threading.Lock()
    last_trigger: dict = {}

    def _stop(_sig, _frame):
        stop_event.set()

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)

    # Start Button 2 (0xe02a) kernel-journal fallback watcher thread
    watcher = threading.Thread(
        target=start_wmi_kmsg_watcher,
        args=(stop_event, debounce_lock, last_trigger),
        daemon=True,
    )
    watcher.start()

    fds = discover_event_devices()
    last_scan = time.monotonic()

    while not stop_event.is_set():
        # Reap finished child processes without interfering with subprocess calls
        try:
            while os.waitpid(-1, os.WNOHANG)[0] > 0:
                pass
        except ChildProcessError:
            pass

        now = time.monotonic()
        if not fds and now - last_scan >= 5.0:
            fds = discover_event_devices()
            last_scan = now
            if not fds:
                time.sleep(1.0)
                continue

        if not fds:
            time.sleep(0.5)
            continue

        try:
            ready, _, _ = select.select(list(fds.keys()), [], [], 1.0)
        except InterruptedError:
            continue

        for fd in ready:
            try:
                data = os.read(fd, EVENT_SIZE * 16)
            except OSError:
                ev_path, dev_name = fds.pop(fd, ("?", "?"))
                print(f"[WARN] Lost device {ev_path} ({dev_name})", flush=True)
                try:
                    os.close(fd)
                except OSError:
                    pass
                continue

            if not data:
                continue

            ev_path, dev_name = fds[fd]
            for offset in range(0, len(data) - (len(data) % EVENT_SIZE), EVENT_SIZE):
                _sec, _usec, ev_type, code, value = struct.unpack_from(EVENT_FMT, data, offset)
                if ev_type != EV_KEY or value != 1:
                    continue

                logical_key = None
                if dev_name == "Quickstart Button 1" and code in (KEY_UNKNOWN, KEY_PROG1):
                    logical_key = "KEY_PROG1"
                elif dev_name == "Dell WMI hotkeys" and code == KEY_PROG2:
                    logical_key = "KEY_PROG2"

                if not logical_key:
                    continue

                with debounce_lock:
                    t = time.monotonic()
                    if t - last_trigger.get(logical_key, 0.0) < 0.18:
                        continue
                    last_trigger[logical_key] = t

                mapping = load_config()
                act = mapping.get(logical_key)
                print(f"[EVENT] {dev_name} (code={code}) -> {logical_key} => {act}", flush=True)
                if act:
                    dispatch(act)

    for fd in list(fds.keys()):
        try:
            os.close(fd)
        except OSError:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
