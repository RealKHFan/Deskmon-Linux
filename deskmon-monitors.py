#!/usr/bin/env python3
"""
List your monitors in the order Proton (Wine) numbers them, so Deskmon can be
started on a monitor by its name (e.g. DP-2) instead of by a number.

Wine numbers monitors like Windows: the primary monitor is 1, the others follow
in the order the X server (Xwayland) lists them. That order can change while
the computer runs, e.g. when a monitor is switched off and on again, which is
why a fixed number can suddenly point at the wrong monitor.

Usage:
  deskmon-monitors.py               list monitors with their number
  deskmon-monitors.py --index NAME  print the number of monitor NAME (exit 1 if not connected)
  deskmon-monitors.py --size NAME   print WIDTH HEIGHT of monitor NAME
"""
import ctypes
import ctypes.util
import re
import subprocess
import sys


class XRRMonitorInfo(ctypes.Structure):
    _fields_ = [
        ("name", ctypes.c_ulong),
        ("primary", ctypes.c_int),
        ("automatic", ctypes.c_int),
        ("noutput", ctypes.c_int),
        ("x", ctypes.c_int),
        ("y", ctypes.c_int),
        ("width", ctypes.c_int),
        ("height", ctypes.c_int),
        ("mwidth", ctypes.c_int),
        ("mheight", ctypes.c_int),
        ("outputs", ctypes.c_void_p),
    ]


def load(name, fallback):
    return ctypes.CDLL(ctypes.util.find_library(name) or fallback)


def monitors_via_xlib():
    x11 = load("X11", "libX11.so.6")
    xrr = load("Xrandr", "libXrandr.so.2")
    x11.XOpenDisplay.restype = ctypes.c_void_p
    x11.XOpenDisplay.argtypes = [ctypes.c_char_p]
    x11.XDefaultRootWindow.restype = ctypes.c_ulong
    x11.XDefaultRootWindow.argtypes = [ctypes.c_void_p]
    x11.XGetAtomName.restype = ctypes.c_void_p
    x11.XGetAtomName.argtypes = [ctypes.c_void_p, ctypes.c_ulong]
    x11.XFree.argtypes = [ctypes.c_void_p]
    x11.XCloseDisplay.argtypes = [ctypes.c_void_p]
    xrr.XRRGetMonitors.restype = ctypes.POINTER(XRRMonitorInfo)
    xrr.XRRGetMonitors.argtypes = [ctypes.c_void_p, ctypes.c_ulong, ctypes.c_int, ctypes.POINTER(ctypes.c_int)]
    xrr.XRRFreeMonitors.argtypes = [ctypes.POINTER(XRRMonitorInfo)]
    xrr.XRRQueryVersion.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_int), ctypes.POINTER(ctypes.c_int)]

    dpy = x11.XOpenDisplay(None)
    if not dpy:
        raise OSError("cannot open the X display (is DISPLAY set?)")
    try:
        major, minor = ctypes.c_int(), ctypes.c_int()
        if not xrr.XRRQueryVersion(dpy, ctypes.byref(major), ctypes.byref(minor)):
            raise OSError("the X server has no RandR")
        count = ctypes.c_int()
        info = xrr.XRRGetMonitors(dpy, x11.XDefaultRootWindow(dpy), 1, ctypes.byref(count))
        if not info:
            raise OSError("XRRGetMonitors failed")
        result = []
        for i in range(count.value):
            m = info[i]
            ptr = x11.XGetAtomName(dpy, m.name)
            name = ctypes.string_at(ptr).decode(errors="replace") if ptr else f"monitor-{i}"
            if ptr:
                x11.XFree(ptr)
            result.append({"name": name, "primary": bool(m.primary),
                           "x": m.x, "y": m.y, "w": m.width, "h": m.height})
        xrr.XRRFreeMonitors(info)
        return result
    finally:
        x11.XCloseDisplay(dpy)


LINE = re.compile(r"^\s*\d+:\s*\+?(\*?)(\S+)\s+(\d+)/\d+x(\d+)/\d+([+-]\d+)([+-]\d+)")


def monitors_via_xrandr():
    out = subprocess.run(["xrandr", "--listactivemonitors"], capture_output=True, text=True, check=True).stdout
    result = []
    for line in out.splitlines():
        m = LINE.match(line)
        if m:
            result.append({"name": m.group(2), "primary": m.group(1) == "*",
                           "x": int(m.group(5)), "y": int(m.group(6)),
                           "w": int(m.group(3)), "h": int(m.group(4))})
    return result


def monitors():
    errors = []
    for source in (monitors_via_xlib, monitors_via_xrandr):
        try:
            found = source()
        except Exception as e:  # noqa: BLE001 - try the next source
            errors.append(f"{source.__name__}: {e}")
            continue
        if found:
            # Wine puts the primary monitor first and keeps the X server's order for the rest.
            return [m for m in found if m["primary"]] + [m for m in found if not m["primary"]]
    raise OSError("; ".join(errors) or "no monitors found")


def find(name, mons):
    for number, m in enumerate(mons, 1):
        if m["name"].lower() == name.lower():
            return number, m
    return None, None


def main():
    try:
        mons = monitors()
    except OSError as e:
        print(f"deskmon-monitors: {e}", file=sys.stderr)
        return 2
    if len(sys.argv) == 3 and sys.argv[1] in ("--index", "--size"):
        number, m = find(sys.argv[2], mons)
        if m is None:
            return 1
        print(number if sys.argv[1] == "--index" else f"{m['w']} {m['h']}")
        return 0
    if len(sys.argv) != 1:
        print(__doc__)
        return 2
    for number, m in enumerate(mons, 1):
        print(f"{number}  {m['name']:<10} {m['w']}x{m['h']} at {m['x']},{m['y']}"
              + ("  (primary)" if m["primary"] else ""))
    return 0


if __name__ == "__main__":
    sys.exit(main())
