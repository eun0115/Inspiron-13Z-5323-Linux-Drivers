#!/usr/bin/env python3
"""
dell5323-osd.py
Lightweight, zero-lag Instant Launch floating Icon OSD popup for the
Dell Inspiron 13z 5323 (replaces slow GNOME text notifications for Button 3).

Architecture:
  - Uses XWayland/X11 override-redirect Gtk.WindowType.POPUP so Ubuntu Dock /
    taskbar / Alt-Tab NEVER show an app icon when Button 3 is pressed, and the
    pill sits cleanly at bottom-center like Ubuntu's native Volume/Brightness OSD.
  - Resident GTK 3 process (0% CPU when hidden, pure 2D safe on Ivy Bridge HD 4000)
  - Listens on $XDG_RUNTIME_DIR/dell5323-osd.fifo (<1 ms trigger from bash!)
  - Never steals keyboard/mouse focus and auto-hides cleanly in 650 ms
"""

import os
import shutil
import signal
import stat
import subprocess
import sys

# Ensure DISPLAY is available from systemd user session before initializing GDK
if not os.environ.get("DISPLAY") and shutil.which("systemctl"):
    try:
        out = subprocess.check_output(
            ["systemctl", "--user", "show-environment"],
            text=True,
            stderr=subprocess.DEVNULL,
            timeout=1.0,
        )
        for line in out.splitlines():
            if line.startswith("DISPLAY=") and line.split("=", 1)[1]:
                os.environ["DISPLAY"] = line.split("=", 1)[1]
                break
    except (OSError, subprocess.SubprocessError):
        pass

# Force X11/XWayland backend so Gtk.WindowType.POPUP uses X11 override-redirect:
# - NEVER appears in Ubuntu Dock / taskbar / Alt-Tab
# - Supports exact bottom-center positioning matching native GNOME OSD
if os.environ.get("DISPLAY"):
    os.environ["GDK_BACKEND"] = "x11"
else:
    # Without XWayland/X11, avoid creating a Wayland xdg_toplevel that flashes in the dock;
    # exit cleanly so dell5323-run-button3 uses its 650 ms CloseNotification fallback.
    sys.exit(0)

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GLib, Gtk

def get_private_runtime_dir() -> str:
    xdg = os.environ.get("XDG_RUNTIME_DIR", "")
    if xdg and os.path.isdir(xdg):
        return xdg
    cache = os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache"))
    fallback = os.path.join(cache, "dell5323-runtime")
    os.makedirs(fallback, mode=0o700, exist_ok=True)
    return fallback


RUNTIME_DIR = get_private_runtime_dir()
FIFO_PATH = os.path.join(RUNTIME_DIR, "dell5323-osd.fifo")
PID_PATH = os.path.join(RUNTIME_DIR, "dell5323-osd.pid")

DEFAULT_DURATION_MS = 1500

OSD_CSS = b"""
window.dell5323-osd {
    background-color: transparent;
}
box.dell5323-osd-pill {
    background-color: rgba(24, 24, 28, 0.90);
    border: 1px solid rgba(255, 255, 255, 0.16);
    border-radius: 20px;
    padding: 16px 26px;
}
image.dell5323-osd-icon {
    color: #ffffff;
    -gtk-icon-style: symbolic;
}
label.dell5323-osd-label {
    color: #ffffff;
    font-size: 11.5pt;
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

        # Gtk.WindowType.POPUP on X11/XWayland -> override-redirect window:
        # zero taskbar/dock icon, zero focus theft, exact bottom-center placement.
        self.win = Gtk.Window(type=Gtk.WindowType.POPUP)
        self.win.set_decorated(False)
        self.win.set_resizable(False)
        self.win.set_accept_focus(False)
        self.win.set_focus_on_map(False)
        self.win.set_skip_taskbar_hint(True)
        self.win.set_skip_pager_hint(True)
        self.win.set_keep_above(True)
        self.win.stick()
        self.win.set_app_paintable(True)
        self.win.get_style_context().add_class("dell5323-osd")

        if screen is not None:
            visual = screen.get_rgba_visual()
            if visual is not None:
                self.win.set_visual(visual)

        pill = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        pill.set_halign(Gtk.Align.CENTER)
        pill.set_valign(Gtk.Align.CENTER)
        pill.get_style_context().add_class("dell5323-osd-pill")

        self.icon_widget = Gtk.Image()
        self.icon_widget.set_pixel_size(48)
        self.icon_widget.get_style_context().add_class("dell5323-osd-icon")
        pill.pack_start(self.icon_widget, False, False, 0)

        self.label_widget = Gtk.Label()
        self.label_widget.get_style_context().add_class("dell5323-osd-label")
        pill.pack_start(self.label_widget, False, False, 0)

        self.win.add(pill)
        self.hide_timer_id = 0
        self.buf = ""

    def _position_bottom_center(self) -> None:
        display = Gdk.Display.get_default()
        if display is None:
            return
        mon = display.get_primary_monitor() or display.get_monitor(0)
        if mon is None:
            return
        geo = mon.get_geometry()
        _min_w, nat_w = self.win.get_preferred_width()
        _min_h, nat_h = self.win.get_preferred_height()
        w = max(nat_w, 120)
        h = max(nat_h, 96)
        x = geo.x + (geo.width - w) // 2
        y = geo.y + int(geo.height * 0.78) - (h // 2)
        self.win.move(x, y)

    def _hide(self) -> bool:
        self.hide_timer_id = 0
        self.win.hide()
        return GLib.SOURCE_REMOVE

    def show_icon(self, icon_name: str, label_text: str, duration_ms: int = DEFAULT_DURATION_MS) -> None:
        if self.hide_timer_id:
            GLib.source_remove(self.hide_timer_id)
            self.hide_timer_id = 0

        self.icon_widget.set_from_icon_name(icon_name or "preferences-system-symbolic", Gtk.IconSize.DIALOG)
        self.icon_widget.set_pixel_size(48)

        if label_text:
            self.label_widget.set_text(label_text)
            self.label_widget.set_no_show_all(False)
            self.label_widget.show()
        else:
            self.label_widget.hide()
            self.label_widget.set_no_show_all(True)

        self.win.resize(1, 1)
        self._position_bottom_center()
        self.win.show_all()
        if not label_text:
            self.label_widget.hide()
        self._position_bottom_center()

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
