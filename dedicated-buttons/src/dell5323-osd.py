#!/usr/bin/env python3
"""
dell5323-osd.py
Lightweight, zero-lag Instant Launch floating Icon OSD popup for the
Dell Inspiron 13z 5323 (replaces slow GNOME text notifications for Button 3).

Architecture:
  - Resident GTK 3 process (0% CPU when hidden, pure software/2D safe on HD 4000)
  - Listens on $XDG_RUNTIME_DIR/dell5323-osd.fifo (<1 ms trigger from bash!)
  - Shows a sleek translucent dark icon pill matching GNOME's native OSD style
  - Never steals keyboard/mouse focus and auto-hides cleanly in 650 ms
"""

import os
import signal
import stat
import sys

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GLib, Gtk

RUNTIME_DIR = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
FIFO_PATH = os.path.join(RUNTIME_DIR, "dell5323-osd.fifo")
PID_PATH = os.path.join(RUNTIME_DIR, "dell5323-osd.pid")

DEFAULT_DURATION_MS = 650

OSD_CSS = b"""
window.dell5323-osd {
    background-color: transparent;
}
box.dell5323-osd-pill {
    background-color: rgba(24, 24, 28, 0.90);
    border: 1px solid rgba(255, 255, 255, 0.16);
    border-radius: 20px;
    padding: 18px 26px;
}
image.dell5323-osd-icon {
    color: #ffffff;
    -gtk-icon-style: symbolic;
}
label.dell5323-osd-label {
    color: #ffffff;
    font-size: 12pt;
    font-weight: 600;
}
"""


class InstantLaunchOSD:
    def __init__(self) -> None:
        provider = Gtk.CssProvider()
        provider.load_from_data(OSD_CSS)
        screen = Gdk.Screen.get_default()
        if screen is not None:
            Gtk.StyleContext.add_provider_for_screen(
                screen, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
            )

        self.win = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
        self.win.set_title("Dell 5323 Instant Launch")
        self.win.set_role("osd")
        self.win.set_decorated(False)
        self.win.set_resizable(False)
        self.win.set_accept_focus(False)
        self.win.set_focus_on_map(False)
        self.win.set_skip_taskbar_hint(True)
        self.win.set_skip_pager_hint(True)
        self.win.set_keep_above(True)
        self.win.stick()
        self.win.set_type_hint(Gdk.WindowTypeHint.NOTIFICATION)
        self.win.set_position(Gtk.WindowPosition.CENTER)
        self.win.set_app_paintable(True)
        self.win.get_style_context().add_class("dell5323-osd")

        if screen is not None:
            visual = screen.get_rgba_visual()
            if visual is not None:
                self.win.set_visual(visual)

        pill = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        pill.set_halign(Gtk.Align.CENTER)
        pill.set_valign(Gtk.Align.CENTER)
        pill.get_style_context().add_class("dell5323-osd-pill")

        self.icon_widget = Gtk.Image()
        self.icon_widget.set_pixel_size(52)
        self.icon_widget.get_style_context().add_class("dell5323-osd-icon")
        pill.pack_start(self.icon_widget, False, False, 0)

        self.label_widget = Gtk.Label()
        self.label_widget.get_style_context().add_class("dell5323-osd-label")
        pill.pack_start(self.label_widget, False, False, 0)

        self.win.add(pill)
        self.hide_timer_id = 0
        self.buf = ""

    def _hide(self) -> bool:
        self.hide_timer_id = 0
        self.win.hide()
        return GLib.SOURCE_REMOVE

    def show_icon(self, icon_name: str, label_text: str, duration_ms: int = DEFAULT_DURATION_MS) -> None:
        if self.hide_timer_id:
            GLib.source_remove(self.hide_timer_id)
            self.hide_timer_id = 0

        self.icon_widget.set_from_icon_name(icon_name or "preferences-system-symbolic", Gtk.IconSize.DIALOG)
        self.icon_widget.set_pixel_size(52)

        if label_text:
            self.label_widget.set_text(label_text)
            self.label_widget.set_no_show_all(False)
            self.label_widget.show()
        else:
            self.label_widget.hide()
            self.label_widget.set_no_show_all(True)

        self.win.resize(1, 1)
        self.win.show_all()
        if not label_text:
            self.label_widget.hide()

        self.hide_timer_id = GLib.timeout_add(max(250, min(duration_ms, 3000)), self._hide)

    def on_fifo_readable(self, fd: int, _cond) -> bool:
        try:
            chunk = os.read(fd, 4096).decode("utf-8", errors="ignore")
        except BlockingIOError:
            return GLib.SOURCE_CONTINUE
        except OSError:
            return GLib.SOURCE_CONTINUE

        if not chunk:
            return GLib.SOURCE_CONTINUE

        self.buf += chunk
        lines = self.buf.split("\n")
        self.buf = lines.pop()

        # Process latest complete command so rapid bursts stay instantaneous
        latest = None
        for line in lines:
            line = line.strip()
            if line:
                latest = line
        if latest:
            parts = latest.split("|")
            icon = parts[0].strip() if len(parts) >= 1 else "preferences-system-symbolic"
            label = parts[1].strip() if len(parts) >= 2 else ""
            dur = DEFAULT_DURATION_MS
            if len(parts) >= 3 and parts[2].strip().isdigit():
                dur = int(parts[2].strip())
            self.show_icon(icon, label, dur)

        return GLib.SOURCE_CONTINUE


def setup_fifo() -> int:
    if os.path.exists(FIFO_PATH):
        try:
            if not stat.S_ISFIFO(os.stat(FIFO_PATH).st_mode):
                os.unlink(FIFO_PATH)
        except OSError:
            pass
    if not os.path.exists(FIFO_PATH):
        os.mkfifo(FIFO_PATH, 0o600)
    # Open O_RDWR | O_NONBLOCK so writers never block and EOF never busy-loops
    return os.open(FIFO_PATH, os.O_RDWR | os.O_NONBLOCK)


def cleanup() -> None:
    for path in (PID_PATH, FIFO_PATH):
        try:
            os.unlink(path)
        except OSError:
            pass


def main() -> int:
    with open(PID_PATH, "w", encoding="utf-8") as f:
        f.write(f"{os.getpid()}\n")

    fd = setup_fifo()
    osd = InstantLaunchOSD()
    GLib.io_add_watch(fd, GLib.IO_IN, osd.on_fifo_readable)

    def on_quit() -> bool:
        Gtk.main_quit()
        return GLib.SOURCE_REMOVE

    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, on_quit)
    GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, on_quit)

    try:
        Gtk.main()
    finally:
        try:
            os.close(fd)
        except OSError:
            pass
        cleanup()
    return 0


if __name__ == "__main__":
    sys.exit(main())
