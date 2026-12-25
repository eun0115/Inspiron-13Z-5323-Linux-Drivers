#!/usr/bin/env python3
"""
dell5323-button-config.py
Native Linux replacement for Dell QuickSet Instant Launch (UserBtn.exe)
settings dialog on the Dell Inspiron 13z 5323.

Opened by Dedicated Physical Button 1 (Settings / Gears icon) to configure
the action bound to Dedicated Physical Button 3 (Instant Launch button).
Saves directly to ~/.config/dell5323-buttons.conf, which dell5323-buttons-daemon
reloads dynamically on the next press.
"""

import configparser
import os
import shutil
import subprocess
import sys

USER_CONFIG_PATH = os.path.expanduser("~/.config/dell5323-buttons.conf")
SYSTEM_CONFIG_PATH = "/etc/dell5323-buttons.conf"

# Presets shown in the Instant Launch mapper UI
PRESETS = [
    ("toggle-mic-mute", "Toggle Microphone Mute (Default)"),
    ("toggle-speaker-mute", "Toggle Speaker / Output Mute"),
    ("cycle-maxxaudio", "Cycle MaxxAudio 4 Sound Mode"),
    ("open-settings", "Open System Settings"),
    ("xdg-open https://", "Open Default Web Browser"),
    ("gnome-calculator", "Open Calculator"),
    ("x-terminal-emulator", "Open Terminal"),
    ("none", "Disabled (Do Nothing)"),
]


def read_config() -> configparser.ConfigParser:
    cfg = configparser.ConfigParser()
    cfg.optionxform = str  # preserve uppercase KEY_* names
    cfg["buttons"] = {
        "KEY_PROG1": "open-button3-config",
        "KEY_PROG2": "cycle-maxxaudio",
        "KEY_PROG3": "toggle-mic-mute",
        "KEY_PROG4": "toggle-mic-mute",
        "KEY_CONFIG": "open-button3-config",
    }
    for path in (SYSTEM_CONFIG_PATH, USER_CONFIG_PATH):
        if os.path.isfile(path):
            cfg.read(path)
    if "buttons" not in cfg:
        cfg["buttons"] = {}
    return cfg


def save_button3_action(action: str) -> None:
    cleaned = action.replace("\r", "").replace("\n", "").strip() or "none"
    cfg = read_config()
    cfg["buttons"]["KEY_PROG3"] = cleaned
    cfg["buttons"]["KEY_PROG4"] = cleaned
    os.makedirs(os.path.dirname(USER_CONFIG_PATH), exist_ok=True)
    with open(USER_CONFIG_PATH, "w", encoding="utf-8") as f:
        f.write("# Dell Inspiron 13z 5323 Dedicated Physical Buttons User Config\n")
        f.write("# Managed by dell5323-button-config (Button 1 Settings UI)\n\n")
        cfg.write(f)


def _private_runtime_dir() -> str:
    xdg = os.environ.get("XDG_RUNTIME_DIR", "")
    if xdg and os.path.isdir(xdg):
        return xdg
    cache = os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache"))
    return os.path.join(cache, "dell5323-runtime")


def notify_saved(action: str) -> None:
    runtime_dir = _private_runtime_dir()
    fifo = os.path.join(runtime_dir, "dell5323-osd.fifo")
    pid_file = os.path.join(runtime_dir, "dell5323-osd.pid")
    if os.path.exists(fifo) and os.path.isfile(pid_file):
        try:
            with open(pid_file, "r", encoding="utf-8") as pf:
                pid = int(pf.read().strip())
            os.kill(pid, 0)
            with open(fifo, "w", encoding="utf-8") as ff:
                ff.write(f"emblem-ok-symbolic|Saved: {action}|1500\n")
            return
        except (OSError, ValueError):
            pass

    if shutil.which("notify-send"):
        try:
            subprocess.run(
                [
                    "notify-send",
                    "-a", "Dell Instant Launch",
                    "-i", "preferences-system",
                    "-t", "900",
                    "-h", "boolean:transient:true",
                    "-h", "string:x-canonical-private-synchronous:dell5323-button3",
                    "Button 3 Updated",
                    f"Instant Launch button mapped to: {action}",
                ],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=1.5,
                check=False,
            )
        except (OSError, subprocess.SubprocessError):
            pass


def run_gtk4_ui(current_action: str) -> int:
    # Force pure CPU Cairo renderer on Intel HD Graphics 4000 (Ivy Bridge)
    # to prevent Mesa/Vulkan/NGL i915 GPU hangs while video is playing.
    os.environ["GSK_RENDERER"] = "cairo"
    import gi

    gi.require_version("Gtk", "4.0")
    from gi.repository import Gtk

    app = Gtk.Application(application_id="org.dell5323.InstantLaunchConfig")

    def on_activate(application):
        win = Gtk.ApplicationWindow(
            application=application,
            title="Dell Inspiron 13z 5323 — Instant Launch Settings",
        )
        win.set_default_size(460, 240)

        vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        vbox.set_margin_top(16)
        vbox.set_margin_bottom(16)
        vbox.set_margin_start(16)
        vbox.set_margin_end(16)
        win.set_child(vbox)

        header = Gtk.Label()
        header.set_markup(
            "<b>Configure Dedicated Button 3 (Instant Launch)</b>\n"
            "<small>Choose a built-in action or enter a custom Linux command below.</small>"
        )
        header.set_xalign(0.0)
        vbox.append(header)

        preset_values = [p[0] for p in PRESETS]
        labels = [p[1] for p in PRESETS] + ["Custom Command..."]
        dropdown = Gtk.DropDown.new_from_strings(labels)

        custom_entry = Gtk.Entry()
        custom_entry.set_placeholder_text("e.g. firefox, gnome-terminal, /path/to/script.sh")

        if current_action in preset_values:
            dropdown.set_selected(preset_values.index(current_action))
            custom_entry.set_text("")
            custom_entry.set_sensitive(False)
        else:
            dropdown.set_selected(len(PRESETS))
            custom_entry.set_text(current_action)
            custom_entry.set_sensitive(True)

        def on_selected_changed(dd, _pspec):
            is_custom = dd.get_selected() == len(PRESETS)
            custom_entry.set_sensitive(is_custom)
            if is_custom:
                custom_entry.grab_focus()

        dropdown.connect("notify::selected", on_selected_changed)
        vbox.append(dropdown)

        custom_label = Gtk.Label(label="Custom command:")
        custom_label.set_xalign(0.0)
        vbox.append(custom_label)
        vbox.append(custom_entry)

        status_label = Gtk.Label()
        status_label.set_markup(f"<small>Config file: {USER_CONFIG_PATH}</small>")
        status_label.set_xalign(0.0)
        vbox.append(status_label)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        btn_box.set_halign(Gtk.Align.END)
        vbox.append(btn_box)

        cancel_btn = Gtk.Button(label="Cancel")
        cancel_btn.connect("clicked", lambda _b: win.close())
        btn_box.append(cancel_btn)

        save_btn = Gtk.Button(label="Save")
        save_btn.add_css_class("suggested-action")

        def on_save(_b):
            idx = dropdown.get_selected()
            if idx == len(PRESETS):
                chosen = custom_entry.get_text().strip() or "none"
            else:
                chosen = PRESETS[idx][0]
            save_button3_action(chosen)
            notify_saved(chosen)
            win.close()

        save_btn.connect("clicked", on_save)
        btn_box.append(save_btn)
        win.present()

    app.connect("activate", on_activate)
    return app.run([])


def run_gtk_ui(current_action: str) -> int:
    import gi

    gi.require_version("Gtk", "3.0")
    from gi.repository import Gtk

    win = Gtk.Window(title="Dell Inspiron 13z 5323 — Instant Launch Settings")
    win.set_default_size(460, 260)
    win.set_border_width(16)
    win.set_position(Gtk.WindowPosition.CENTER)

    vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
    win.add(vbox)

    header = Gtk.Label()
    header.set_markup(
        "<b>Configure Dedicated Button 3 (Instant Launch)</b>\n"
        "<small>Choose a built-in action or enter a custom Linux command below.</small>"
    )
    header.set_xalign(0.0)
    vbox.pack_start(header, False, False, 0)

    combo = Gtk.ComboBoxText()
    preset_values = [p[0] for p in PRESETS]
    for _val, label in PRESETS:
        combo.append_text(label)
    combo.append_text("Custom Command...")

    custom_entry = Gtk.Entry()
    custom_entry.set_placeholder_text("e.g. firefox, gnome-terminal, /path/to/script.sh")

    if current_action in preset_values:
        combo.set_active(preset_values.index(current_action))
        custom_entry.set_text("")
        custom_entry.set_sensitive(False)
    else:
        combo.set_active(len(PRESETS))
        custom_entry.set_text(current_action)
        custom_entry.set_sensitive(True)

    def on_combo_changed(cb):
        is_custom = cb.get_active() == len(PRESETS)
        custom_entry.set_sensitive(is_custom)
        if is_custom:
            custom_entry.grab_focus()

    combo.connect("changed", on_combo_changed)
    vbox.pack_start(combo, False, False, 0)

    custom_label = Gtk.Label(label="Custom command:")
    custom_label.set_xalign(0.0)
    vbox.pack_start(custom_label, False, False, 0)
    vbox.pack_start(custom_entry, False, False, 0)

    status_label = Gtk.Label()
    status_label.set_markup(f"<small>Config file: {USER_CONFIG_PATH}</small>")
    status_label.set_xalign(0.0)
    vbox.pack_start(status_label, False, False, 0)

    btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    btn_box.set_halign(Gtk.Align.END)
    vbox.pack_end(btn_box, False, False, 0)

    cancel_btn = Gtk.Button(label="Cancel")
    cancel_btn.connect("clicked", lambda _b: Gtk.main_quit())
    btn_box.pack_start(cancel_btn, False, False, 0)

    save_btn = Gtk.Button(label="Save")
    save_btn.get_style_context().add_class("suggested-action")

    def on_save(_b):
        idx = combo.get_active()
        if idx == len(PRESETS):
            chosen = custom_entry.get_text().strip() or "none"
        else:
            chosen = PRESETS[idx][0]
        save_button3_action(chosen)
        notify_saved(chosen)
        Gtk.main_quit()

    save_btn.connect("clicked", on_save)
    btn_box.pack_start(save_btn, False, False, 0)

    win.connect("destroy", Gtk.main_quit)
    win.show_all()
    Gtk.main()
    return 0


def run_zenity_ui(current_action: str) -> int:
    args = [
        "zenity",
        "--list",
        "--radiolist",
        "--width=480",
        "--height=360",
        "--title=Dell Inspiron 13z 5323 — Instant Launch Settings",
        "--text=Select action for Dedicated Button 3:",
        "--column=Pick",
        "--column=Action",
        "--column=Description",
    ]
    for val, label in PRESETS:
        args.extend(["TRUE" if val == current_action else "FALSE", val, label])
    args.extend(["FALSE", "__custom__", "Enter a custom command..."])

    res = subprocess.run(args, capture_output=True, text=True, check=False)
    if res.returncode != 0:
        return 0
    chosen = (res.stdout or "").strip()
    if chosen == "__custom__":
        ent = subprocess.run(
            [
                "zenity",
                "--entry",
                "--title=Custom Command for Button 3",
                "--text=Enter command to run when Button 3 is pressed:",
                f"--entry-text={current_action}",
            ],
            capture_output=True,
            text=True,
            check=False,
        )
        if ent.returncode != 0:
            return 0
        chosen = (ent.stdout or "").strip() or "none"
    if chosen:
        save_button3_action(chosen)
        notify_saved(chosen)
    return 0


def main() -> int:
    cfg = read_config()
    current = cfg["buttons"].get("KEY_PROG3", "toggle-mic-mute")

    # Prefer GTK 3 first (zero-hang on Ivy Bridge HD 4000), then GTK 4 (Cairo), then Zenity
    for ui_fn in (run_gtk_ui, run_gtk4_ui):
        try:
            return ui_fn(current)
        except Exception:
            continue

    if shutil.which("zenity"):
        return run_zenity_ui(current)
    print(f"Current Button 3 action: {current}")
    print(f"Edit {USER_CONFIG_PATH} to change KEY_PROG3.")
    return 1


if __name__ == "__main__":
    sys.exit(main())
