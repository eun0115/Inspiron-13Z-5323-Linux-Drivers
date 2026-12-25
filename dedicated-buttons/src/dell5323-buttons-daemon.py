#!/usr/bin/env python3
"""
dell5323-buttons-daemon.py
Zero-DKMS, Secure-Boot-safe userspace button handler for the Dell Inspiron 13z 5323.

Hardware mapping confirmed on Ubuntu 26.04.1 LTS (Kernel 7.0.0-56-generic):
  - Button 1 (Settings / QuickSet mapper):
      Upstream "Quickstart Button 1" (ACPI PNP0C32:00, phys quickstart/input*, KEY_UNKNOWN=240)
      -> Opens dell5323-button-config (GTK3/GTK4-Cairo GUI to remap Button 3)
  - Button 2 (MaxxAudio icon):
      Dell WMI event 0x0000 / 0xe02a (press) + 0xe02b (release)
      -> Supports BOTH native KEY_PROG2 (when upstream dell-wmi patch is present)
         AND Secure-Boot-safe auto-restarting journalctl -k watcher for 'code 0xe02a pressed'
      -> Runs dell5323-audio-mode cycle
  - Button 3 (Instant Launch / Mic Mute):
      PS/2 atkbd scancode 0x60 mapped to !KEY_PROG3 (force_release + XF86Launch3) via udev hwdb
      -> Handled by GNOME shortcut running dell5323-run-button3 (no root keyboard sniffer!)
"""

import configparser
import glob
import logging
import os
import select
import shlex
import shutil
import signal
import struct
import subprocess
import sys
import threading
import time

logging.basicConfig(
    level=logging.INFO,
    format="[%(levelname)s] %(message)s",
    stream=sys.stdout,
)
log = logging.getLogger("dell5323-buttons")

EVENT_FMT = "llHHi"
EVENT_SIZE = struct.calcsize(EVENT_FMT)
EV_KEY = 0x01

KEY_PROG1 = 148
KEY_PROG2 = 149
KEY_UNKNOWN = 240

TARGET_NAMES = (
    "Quickstart Button 1",
    "Quickstart Button 2",
    "Dell WMI hotkeys",
)
TARGET_SYSFS_MARKERS = (
    "PNP0C32:00",
    "PNP0C32:01",
    "9DBB5994-A997-11DA-B012-B622A1EF5492",
)

DEFAULT_CONFIG_PATH = os.path.expanduser("~/.config/dell5323-buttons.conf")
SYSTEM_CONFIG_PATH = "/etc/dell5323-buttons.conf"

_config_proc = None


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
                    "-t", "1500",
                    "-h", "boolean:transient:true",
                    "-h", "string:x-canonical-private-synchronous:dell5323-buttons",
                    title,
                    body,
                ],
                env=desktop_env(),
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            pass


def spawn_argv(argv: list) -> subprocess.Popen | None:
    if not argv:
        return None
    try:
        return subprocess.Popen(
            argv,
            env=desktop_env(),
            stdin=subprocess.DEVNULL,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    except OSError as exc:
        log.warning("Failed to launch %s: %s", argv[0], exc)
        return None


def action_open_button3_config() -> None:
    global _config_proc
    if _config_proc is not None and _config_proc.poll() is None:
        return
    cli = shutil.which("dell5323-button-config")
    if cli:
        _config_proc = spawn_argv([cli])
    else:
        notify("Dell Instant Launch", "dell5323-button-config not found.")


def action_cycle_maxxaudio() -> None:
    cli = shutil.which("dell5323-audio-mode")
    if cli:
        spawn_argv([cli, "cycle"])
    else:
        notify("Dell MaxxAudio Button", "Install Project B (dell5323-audio-mode) to switch audio modes.")


def action_run_button3() -> None:
    cli = shutil.which("dell5323-run-button3")
    if cli:
        spawn_argv([cli])


def load_config() -> dict:
    mapping = {
        "KEY_PROG1": "open-button3-config",
        "KEY_PROG2": "cycle-maxxaudio",
        "KEY_PROG3": "toggle-mic-mute",
    }
    cfg = configparser.ConfigParser()
    for path in (SYSTEM_CONFIG_PATH, DEFAULT_CONFIG_PATH):
        if os.path.isfile(path):
            try:
                cfg.read(path, encoding="utf-8")
                if "buttons" in cfg:
                    for k, v in cfg["buttons"].items():
                        cleaned = v.replace("\r", "").replace("\n", "").strip()
                        mapping[k.upper()] = cleaned
            except (configparser.Error, OSError) as exc:
                log.warning("Ignoring malformed config %s: %s", path, exc)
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
                spawn_argv([cmd])
                return
    else:
        # Tokenize safely without shell=True to avoid shell-injection risks
        try:
            argv = shlex.split(action_spec)
        except ValueError as exc:
            log.warning("Invalid custom action syntax '%s': %s", action_spec, exc)
            return
        if argv:
            spawn_argv(argv)


def _read_sysfs_str(path: str) -> str:
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            return f.read().strip()
    except OSError:
        return ""


def _classify_input_device(ev_path: str) -> tuple[str, str] | None:
    """
    Identify Dell 5323 button devices using both stable ACPI/WMI sysfs paths
    and device names (avoids brittle name-only matching).
    Returns (role, display_name) where role is 'button1', 'button2_quickstart', or 'dell_wmi'.
    """
    ev_name = os.path.basename(ev_path)
    dev_dir = f"/sys/class/input/{ev_name}/device"
    dev_name = _read_sysfs_str(f"{dev_dir}/name")
    phys = _read_sysfs_str(f"{dev_dir}/phys")
    try:
        real_sysfs = os.path.realpath(dev_dir)
    except OSError:
        real_sysfs = ""

    if "PNP0C32:00" in real_sysfs or phys == "quickstart/input1" or dev_name == "Quickstart Button 1":
        return ("button1", dev_name or "Quickstart Button 1")
    if "PNP0C32:01" in real_sysfs or phys == "quickstart/input2" or dev_name == "Quickstart Button 2":
        return ("button2_quickstart", dev_name or "Quickstart Button 2")
    if "9DBB5994-A997-11DA-B012-B622A1EF5492" in real_sysfs or dev_name == "Dell WMI hotkeys":
        return ("dell_wmi", dev_name or "Dell WMI hotkeys")
    return None


def reconcile_event_devices(fds: dict) -> None:
    """
    Discover and open any missing Dell 5323 event devices without disrupting
    already-open descriptors (handles hotplug & suspend/resume recovery).
    fds maps fd -> (real_ev_path, role, dev_name).
    """
    open_paths = {meta[0] for meta in fds.values()}

    for ev_path in sorted(glob.glob("/dev/input/event*")):
        real_ev = os.path.realpath(ev_path)
        if real_ev in open_paths:
            continue

        classified = _classify_input_device(ev_path)
        if not classified:
            continue
        role, dev_name = classified

        try:
            fd = os.open(real_ev, os.O_RDONLY | os.O_NONBLOCK)
            fds[fd] = (real_ev, role, dev_name)
            open_paths.add(real_ev)
            log.info("Listening on %s (%s, role=%s)", real_ev, dev_name, role)
        except PermissionError:
            log.warning("Permission denied on %s (%s); check udev uaccess rule.", real_ev, dev_name)
        except OSError as exc:
            log.warning("Could not open %s: %s", real_ev, exc)


def start_wmi_kmsg_watcher(stop_event: threading.Event, debounce_lock: threading.Lock, last_trigger: dict) -> None:
    """
    Secure-Boot-safe auto-restarting watcher for Button 2 (MaxxAudio) on stock kernels
    where dell_wmi logs 'Unknown key with type 0x0000 and code 0xe02a pressed'.
    """
    if not shutil.which("journalctl"):
        log.warning("journalctl unavailable; Button 2 requires patched dell-wmi.")
        return

    backoff = 1.0
    while not stop_event.is_set():
        proc = None
        try:
            proc = subprocess.Popen(
                ["journalctl", "-k", "-n", "0", "-f", "-o", "cat"],
                stdout=subprocess.PIPE,
                stderr=subprocess.DEVNULL,
                text=True,
                bufsize=1,
            )
            log.info("Watching kernel journal for Dell WMI Button 2 (0xe02a)...")
            backoff = 1.0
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
                    log.info("Event dell_wmi 0xe02a (Button 2 MaxxAudio) => %s", act)
                    dispatch(act)
        except OSError as exc:
            log.warning("journalctl watcher error: %s", exc)
        finally:
            if proc is not None:
                try:
                    proc.terminate()
                    proc.wait(timeout=1.0)
                except (OSError, subprocess.SubprocessError):
                    pass

        if not stop_event.is_set():
            log.warning("journalctl watcher exited; restarting in %.0fs...", backoff)
            stop_event.wait(backoff)
            backoff = min(backoff * 2.0, 10.0)


def main() -> int:
    stop_event = threading.Event()
    debounce_lock = threading.Lock()
    last_trigger: dict = {}

    def _stop(_sig, _frame):
        stop_event.set()

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)

    watcher = threading.Thread(
        target=start_wmi_kmsg_watcher,
        args=(stop_event, debounce_lock, last_trigger),
        daemon=True,
    )
    watcher.start()

    fds: dict = {}
    reconcile_event_devices(fds)
    last_reconcile = time.monotonic()

    while not stop_event.is_set():
        # Reap finished child processes cleanly
        try:
            while os.waitpid(-1, os.WNOHANG)[0] > 0:
                pass
        except ChildProcessError:
            pass

        now = time.monotonic()
        # Periodically reconcile missing devices (covers hotplug / suspend-resume)
        if now - last_reconcile >= 10.0:
            reconcile_event_devices(fds)
            last_reconcile = now

        if not fds:
            stop_event.wait(1.0)
            continue

        try:
            ready, _, _ = select.select(list(fds.keys()), [], [], 1.0)
        except (InterruptedError, ValueError):
            continue

        lost_any = False
        for fd in ready:
            try:
                data = os.read(fd, EVENT_SIZE * 16)
            except OSError:
                ev_path, _role, dev_name = fds.pop(fd, ("?", "?", "?"))
                log.warning("Lost input device %s (%s); will rediscover.", ev_path, dev_name)
                try:
                    os.close(fd)
                except OSError:
                    pass
                lost_any = True
                continue

            if not data:
                continue

            _ev_path, role, dev_name = fds[fd]
            for offset in range(0, len(data) - (len(data) % EVENT_SIZE), EVENT_SIZE):
                _sec, _usec, ev_type, code, value = struct.unpack_from(EVENT_FMT, data, offset)
                if ev_type != EV_KEY or value != 1:
                    continue

                logical_key = None
                if role == "button1" and code in (KEY_UNKNOWN, KEY_PROG1):
                    logical_key = "KEY_PROG1"
                elif role == "dell_wmi" and code == KEY_PROG2:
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
                log.info("Event %s (code=%d) -> %s => %s", dev_name, code, logical_key, act)
                if act:
                    dispatch(act)

        if lost_any:
            reconcile_event_devices(fds)
            last_reconcile = time.monotonic()

    for fd in list(fds.keys()):
        try:
            os.close(fd)
        except OSError:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
