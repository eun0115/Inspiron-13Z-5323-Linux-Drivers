#!/usr/bin/env python3
"""
dell5323-maxxaudio-tray.py
Lightweight native top-bar StatusNotifierItem indicator for Dell Inspiron 13z 5323
MaxxAudio 4 DSP modes. Works out of the box with Ubuntu's built-in
ubuntu-appindicators GNOME extension using only Gio.DBus (zero extra apt packages).

Features:
  - Instant (<3 ms) icon + label update in the top bar on Button 2 press (SIGUSR1)
  - Click or scroll the top-bar icon to cycle MaxxAudio modes live
  - Middle-click toggles MaxxSense / Off (Bypass)
  - Auto-re-registers if GNOME Shell restarts
"""

import os
import shutil
import signal
import sys

from gi.repository import Gio, GLib

USER_DIR = os.path.join(
    os.environ.get("XDG_CONFIG_HOME", os.path.expanduser("~/.config")),
    "dell5323-maxxaudio",
)
STATE_FILE = os.path.join(USER_DIR, "current_mode")
RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
PID_FILE = os.path.join(RUNTIME_DIR, "dell5323-maxxaudio-tray.pid")
READY_FILE = os.path.join(RUNTIME_DIR, "dell5323-maxxaudio-tray.ready")

BUS_NAME = "org.dell5323.MaxxAudioIndicator"
OBJ_PATH = "/StatusNotifierItem"
SNI_IFACE = "org.kde.StatusNotifierItem"
WATCHER_NAME = "org.kde.StatusNotifierWatcher"
WATCHER_PATH = "/StatusNotifierWatcher"
WATCHER_IFACE = "org.kde.StatusNotifierWatcher"

MODE_META = {
    "maxxsense": ("MaxxSense", "audio-speakers-symbolic", "Maxx"),
    "music": ("Music", "audio-x-generic-symbolic", "Music"),
    "movies": ("Movies", "video-display-symbolic", "Movies"),
    "voice": ("Voice", "audio-input-microphone-symbolic", "Voice"),
    "gaming": ("Gaming", "input-gaming-symbolic", "Gaming"),
    "off": ("Off (Bypass)", "audio-volume-muted-symbolic", "Off"),
}

INTROSPECTION_XML = """
<node>
  <interface name="org.kde.StatusNotifierItem">
    <property name="Category" type="s" access="read"/>
    <property name="Id" type="s" access="read"/>
    <property name="Title" type="s" access="read"/>
    <property name="Status" type="s" access="read"/>
    <property name="WindowId" type="i" access="read"/>
    <property name="IconName" type="s" access="read"/>
    <property name="IconThemePath" type="s" access="read"/>
    <property name="OverlayIconName" type="s" access="read"/>
    <property name="AttentionIconName" type="s" access="read"/>
    <property name="ItemIsMenu" type="b" access="read"/>
    <property name="Menu" type="o" access="read"/>
    <property name="XAyatanaLabel" type="s" access="read"/>
    <property name="XAyatanaLabelGuide" type="s" access="read"/>
    <property name="ToolTip" type="(sa(iiay)ss)" access="read"/>
    <method name="Activate">
      <arg name="x" type="i" direction="in"/>
      <arg name="y" type="i" direction="in"/>
    </method>
    <method name="SecondaryActivate">
      <arg name="x" type="i" direction="in"/>
      <arg name="y" type="i" direction="in"/>
    </method>
    <method name="ContextMenu">
      <arg name="x" type="i" direction="in"/>
      <arg name="y" type="i" direction="in"/>
    </method>
    <method name="Scroll">
      <arg name="delta" type="i" direction="in"/>
      <arg name="orientation" type="s" direction="in"/>
    </method>
    <signal name="NewTitle"/>
    <signal name="NewIcon"/>
    <signal name="NewAttentionIcon"/>
    <signal name="NewOverlayIcon"/>
    <signal name="NewToolTip"/>
    <signal name="NewStatus">
      <arg name="status" type="s"/>
    </signal>
    <signal name="XAyatanaNewLabel">
      <arg name="label" type="s"/>
      <arg name="guide" type="s"/>
    </signal>
  </interface>
</node>
"""


def read_current_mode() -> str:
    try:
        with open(STATE_FILE, "r", encoding="utf-8") as f:
            m = f.read().strip().lower()
            if m in MODE_META:
                return m
    except OSError:
        pass
    return "maxxsense"


class MaxxAudioTray:
    def __init__(self) -> None:
        self.mode = read_current_mode()
        self.conn = None
        self.reg_id = 0
        self.node_info = Gio.DBusNodeInfo.new_for_xml(INTROSPECTION_XML)
        self.iface_info = self.node_info.interfaces[0]
        self.file_monitor = None

    def _meta(self):
        return MODE_META.get(self.mode, MODE_META["maxxsense"])

    def _spawn_audio_cli(self, *args: str) -> None:
        cli = shutil.which("dell5323-audio-mode")
        if cli:
            try:
                Gio.Subprocess.new(
                    [cli, *args],
                    Gio.SubprocessFlags.STDIN_INHERIT
                    | Gio.SubprocessFlags.STDOUT_SILENCE
                    | Gio.SubprocessFlags.STDERR_SILENCE,
                )
            except GLib.Error:
                pass

    def on_method_call(self, _conn, _sender, _path, _iface, method_name, _params, invocation) -> None:
        if method_name in ("Activate", "ContextMenu", "Scroll"):
            self._spawn_audio_cli("cycle")
        elif method_name == "SecondaryActivate":
            target = "maxxsense" if self.mode == "off" else "off"
            self._spawn_audio_cli("set", target)
        invocation.return_value(None)

    def on_get_property(self, _conn, _sender, _path, _iface, prop_name):
        pretty, icon, short_label = self._meta()
        if prop_name == "Category":
            return GLib.Variant("s", "Hardware")
        if prop_name == "Id":
            return GLib.Variant("s", "dell5323-maxxaudio")
        if prop_name == "Title":
            return GLib.Variant("s", f"MaxxAudio: {pretty}")
        if prop_name == "Status":
            return GLib.Variant("s", "Active")
        if prop_name == "WindowId":
            return GLib.Variant("i", 0)
        if prop_name == "IconName":
            return GLib.Variant("s", icon)
        if prop_name == "IconThemePath":
            return GLib.Variant("s", "")
        if prop_name == "OverlayIconName":
            return GLib.Variant("s", "")
        if prop_name == "AttentionIconName":
            return GLib.Variant("s", "")
        if prop_name == "ItemIsMenu":
            return GLib.Variant("b", False)
        if prop_name == "Menu":
            return GLib.Variant("o", "/NO_DBUSMENU")
        if prop_name == "XAyatanaLabel":
            return GLib.Variant("s", short_label)
        if prop_name == "XAyatanaLabelGuide":
            return GLib.Variant("s", "Movies")
        if prop_name == "ToolTip":
            return GLib.Variant(
                "(sa(iiay)ss)",
                (icon, [], "Dell MaxxAudio 4", f"Mode: {pretty} (Click to switch)"),
            )
        return None

    def refresh(self) -> bool:
        new_mode = read_current_mode()
        self.mode = new_mode
        if self.conn is None:
            return GLib.SOURCE_CONTINUE
        _pretty, _icon, short_label = self._meta()
        try:
            self.conn.emit_signal(None, OBJ_PATH, SNI_IFACE, "NewIcon", None)
            self.conn.emit_signal(None, OBJ_PATH, SNI_IFACE, "NewTitle", None)
            self.conn.emit_signal(None, OBJ_PATH, SNI_IFACE, "NewToolTip", None)
            self.conn.emit_signal(
                None,
                OBJ_PATH,
                SNI_IFACE,
                "XAyatanaNewLabel",
                GLib.Variant("(ss)", (short_label, "Movies")),
            )
        except GLib.Error:
            pass
        return GLib.SOURCE_CONTINUE

    def register_with_watcher(self) -> None:
        if self.conn is None:
            return
        try:
            self.conn.call_sync(
                WATCHER_NAME,
                WATCHER_PATH,
                WATCHER_IFACE,
                "RegisterStatusNotifierItem",
                GLib.Variant("(s)", (OBJ_PATH,)),
                None,
                Gio.DBusCallFlags.NONE,
                1500,
                None,
            )
            with open(READY_FILE, "w", encoding="utf-8") as f:
                f.write("1\n")
            self.refresh()
        except GLib.Error:
            try:
                os.remove(READY_FILE)
            except OSError:
                pass

    def on_watcher_appeared(self, _conn, _name, _owner) -> None:
        self.register_with_watcher()

    def on_watcher_vanished(self, _conn, _name) -> None:
        try:
            os.remove(READY_FILE)
        except OSError:
            pass

    def on_bus_acquired(self, conn, _name) -> None:
        self.conn = conn
        self.reg_id = conn.register_object(
            OBJ_PATH,
            self.iface_info,
            self.on_method_call,
            self.on_get_property,
            None,
        )
        Gio.bus_watch_name_on_connection(
            conn,
            WATCHER_NAME,
            Gio.BusNameWatcherFlags.NONE,
            self.on_watcher_appeared,
            self.on_watcher_vanished,
        )

    def start_file_monitor(self) -> None:
        os.makedirs(USER_DIR, exist_ok=True)
        gfile = Gio.File.new_for_path(STATE_FILE)
        try:
            self.file_monitor = gfile.monitor_file(Gio.FileMonitorFlags.NONE, None)
            self.file_monitor.connect("changed", lambda *_args: self.refresh())
        except GLib.Error:
            pass


def cleanup() -> None:
    for path in (PID_FILE, READY_FILE):
        try:
            os.remove(path)
        except OSError:
            pass


def main() -> int:
    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(f"{os.getpid()}\n")

    tray = MaxxAudioTray()
    tray.start_file_monitor()

    loop = GLib.MainLoop()

    def on_quit() -> bool:
        loop.quit()
        return GLib.SOURCE_REMOVE

    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, tray.refresh)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, on_quit)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, on_quit)

    owner_id = Gio.bus_own_name(
        Gio.BusType.SESSION,
        BUS_NAME,
        Gio.BusNameOwnerFlags.REPLACE | Gio.BusNameOwnerFlags.ALLOW_REPLACEMENT,
        tray.on_bus_acquired,
        None,
        None,
    )

    try:
        loop.run()
    finally:
        Gio.bus_unown_name(owner_id)
        cleanup()
    return 0


if __name__ == "__main__":
    sys.exit(main())
