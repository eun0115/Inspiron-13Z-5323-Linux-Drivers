#!/usr/bin/env python3
"""
dell5323-buttons-daemon.py
Lightweight userspace input event daemon for the Dell Inspiron 13z 5323's
three dedicated physical buttons.

Uses Python 3 standard library only (zero external packages required).
Listens to:
  - "Dell Inspiron 13z 5323 Dedicated Buttons" (dell5323_buttons.ko ACPI PNP0C32)
  - "Dell WMI hotkeys" (upstream dell-wmi)

Default actions match the user's original Windows configuration:
  - Button 1 (Settings)       : Open Instant Launch Button 3 mapper GUI (dell5323-button-config)
  - Button 2 (MaxxAudio)      : Cycle MaxxAudio 4 PipeWire DSP mode (dell5323-audio-mode cycle)
  - Button 3 (Instant Launch) : Toggle Microphone Mute (wpctl / pactl + OSD), configurable via Button 1 GUI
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
import time

# Linux struct input_event on 64-bit: timeval (ll), type (H), code (H), value (i)
EVENT_FMT = "llHHi"
EVENT_SIZE = struct.calcsize(EVENT_FMT)
EV_KEY = 0x01

# Linux input-event-codes.h constants
KEY_NAMES = {
    148: "KEY_PROG1",
    149: "KEY_PROG2",
    171: "KEY_CONFIG",
    190: "KEY_F20",
    202: "KEY_PROG3",
    203: "KEY_PROG4",
    248: "KEY_MICMUTE",
}

TARGET_DEVICE_SUBSTRINGS = (
    "Dell Inspiron 13z 5323 Dedicated Buttons",
    "Dell WMI hotkeys",
)

DEFAULT_CONFIG_PATH = os.path.expanduser("~/.config/dell5323-buttons.conf")
SYSTEM_CONFIG_PATH = "/etc/dell5323-buttons.conf"


def notify(title: str, body: str, icon: str = "preferences-system") -> None:
    if shutil.which("notify-send"):
        try:
            subprocess.Popen(
                [
                    "notify-send",
                    "-a", "Dell 5323 Buttons",
                    "-i", icon,
                    "-h", "string:x-canonical-private-synchronous:dell5323-buttons",
                    title,
                    body,
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            pass


def action_open_settings() -> None:
    for cmd in (
        ["gnome-control-center"],
        ["systemsettings"],
        ["xfce4-settings-manager"],
        ["cinnamon-settings"],
        ["mate-control-center"],
    ):
        if shutil.which(cmd[0]):
            subprocess.Popen(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return
    notify("Dell Settings Button", "No supported desktop Settings app found.")


def action_cycle_maxxaudio() -> None:
    cli = shutil.which("dell5323-audio-mode")
    if cli:
        subprocess.Popen([cli, "cycle"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        notify("Dell MaxxAudio Button", "dell5323-audio-mode not installed yet (see Project B).")


def action_toggle_mic_mute() -> None:
    if shutil.which("wpctl"):
        subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"], check=False)
        res = subprocess.run(
            ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"],
            capture_output=True,
            text=True,
            check=False,
        )
        muted = "MUTED" in (res.stdout or "")
        notify(
            "Microphone",
            "Muted" if muted else "Unmuted",
            icon="microphone-sensitivity-muted" if muted else "microphone-sensitivity-high",
        )
        return

    if shutil.which("pactl"):
        subprocess.run(["pactl", "set-source-mute", "@DEFAULT_SOURCE@", "toggle"], check=False)
        res = subprocess.run(
            ["pactl", "get-source-mute", "@DEFAULT_SOURCE@"],
            capture_output=True,
            text=True,
            check=False,
        )
        muted = "yes" in (res.stdout or "").lower()
        notify(
            "Microphone",
            "Muted" if muted else "Unmuted",
            icon="microphone-sensitivity-muted" if muted else "microphone-sensitivity-high",
        )
        return

    notify("Microphone Mute", "Neither wpctl nor pactl found.")


def action_open_button3_config() -> None:
    cli = shutil.which("dell5323-button-config")
    if cli:
        subprocess.Popen([cli], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    else:
        action_open_settings()


def action_toggle_speaker_mute() -> None:
    if shutil.which("wpctl"):
        subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"], check=False)
        res = subprocess.run(
            ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"],
            capture_output=True,
            text=True,
            check=False,
        )
        muted = "MUTED" in (res.stdout or "")
        notify(
            "Audio Output",
            "Muted" if muted else "Unmuted",
            icon="audio-volume-muted" if muted else "audio-volume-high",
        )
        return
    if shutil.which("pactl"):
        subprocess.run(["pactl", "set-sink-mute", "@DEFAULT_SINK@", "toggle"], check=False)


BUILTIN_ACTIONS = {
    "open-button3-config": action_open_button3_config,
    "open-settings": action_open_settings,
    "cycle-maxxaudio": action_cycle_maxxaudio,
    "toggle-mic-mute": action_toggle_mic_mute,
    "toggle-speaker-mute": action_toggle_speaker_mute,
}


def load_config() -> dict:
    # Default mapping (adjust in ~/.config/dell5323-buttons.conf after running probe-buttons.sh)
    mapping = {
        "KEY_PROG1": "open-button3-config",
        "KEY_PROG2": "cycle-maxxaudio",
        "KEY_PROG3": "toggle-mic-mute",
        "KEY_PROG4": "toggle-mic-mute",
        "KEY_CONFIG": "open-button3-config",
    }

    cfg = configparser.ConfigParser()
    for path in (SYSTEM_CONFIG_PATH, DEFAULT_CONFIG_PATH):
        if os.path.isfile(path):
            cfg.read(path)
            if "buttons" in cfg:
                for k, v in cfg["buttons"].items():
                    mapping[k.upper()] = v.strip()
    return mapping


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

        if any(sub in dev_name for sub in TARGET_DEVICE_SUBSTRINGS):
            try:
                fd = os.open(ev_path, os.O_RDONLY | os.O_NONBLOCK)
                fds[fd] = (ev_path, dev_name)
                print(f"[INFO] Listening on {ev_path}: {dev_name}", flush=True)
            except PermissionError:
                print(f"[WARN] Permission denied opening {ev_path} ({dev_name}); check input group/udev rule.", file=sys.stderr, flush=True)
            except OSError as exc:
                print(f"[WARN] Could not open {ev_path}: {exc}", file=sys.stderr, flush=True)
    return fds


def dispatch_action(action_spec: str) -> None:
    if not action_spec or action_spec.lower() == "none":
        return
    if action_spec in BUILTIN_ACTIONS:
        BUILTIN_ACTIONS[action_spec]()
    else:
        # Custom user command (Dell Instant Launch replacement)
        subprocess.Popen(action_spec, shell=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def main() -> int:
    running = True

    def _stop(_sig, _frame):
        nonlocal running
        running = False

    signal.signal(signal.SIGTERM, _stop)
    signal.signal(signal.SIGINT, _stop)

    mapping = load_config()
    fds = discover_event_devices()
    if not fds:
        print("[WARN] No target Dell button input devices found yet; retrying every 5s...", flush=True)

    last_scan = time.monotonic()
    last_trigger = {}

    while running:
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
                print(f"[WARN] Lost device {ev_path} ({dev_name}); closing.", flush=True)
                try:
                    os.close(fd)
                except OSError:
                    pass
                continue

            if not data:
                continue

            for offset in range(0, len(data) - (len(data) % EVENT_SIZE), EVENT_SIZE):
                _sec, _usec, ev_type, code, value = struct.unpack_from(EVENT_FMT, data, offset)
                if ev_type == EV_KEY and value == 1:
                    key_name = KEY_NAMES.get(code, f"KEY_{code}")
                    # Debounce duplicate rapid reports (250 ms)
                    t = time.monotonic()
                    if t - last_trigger.get(key_name, 0.0) < 0.25:
                        continue
                    last_trigger[key_name] = t
                    # Reload config dynamically so user edits apply immediately
                    mapping = load_config()
                    action = mapping.get(key_name)
                    print(f"[EVENT] {fds[fd][1]} -> {key_name} (code={code}) => {action}", flush=True)
                    if action:
                        dispatch_action(action)

    for fd in list(fds.keys()):
        try:
            os.close(fd)
        except OSError:
            pass
    return 0


if __name__ == "__main__":
    sys.exit(main())
