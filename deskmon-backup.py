#!/usr/bin/env python3
"""
Deskmon save backups: daily, weekly, monthly and yearly, max 7 of each.

deskmon.sh runs this every time you start Deskmon, before the game opens.
The first start of a day makes that day's daily backup and, when the current
week / month / year has none yet, a weekly / monthly / yearly one. Days on
which you don't play get no backup. Each
category keeps its 7 newest backups and deletes older ones.

Backups are incremental: a file that hasn't changed since the previous
backup is stored as a hard link to it, so it takes no extra space. Every
backup folder still looks like a complete copy you can restore from.
Copy files OUT of a backup to restore them; never edit them in place
(hard-linked copies would change too). On a drive without hard links
(e.g. exFAT) every backup is a plain full copy instead.

Where the backups go is set in ~/Games/deskmon/settings.conf:
  BACKUP_DIR    folder for the backups (default ~/Games/deskmon/backups)
  BACKUP_MOUNT  if set, no backup is made while this drive isn't mounted

Usage:
  deskmon-backup.py                 make backups if due (what deskmon.sh runs)
  deskmon-backup.py --force         also replace today's daily backup with a fresh one
  deskmon-backup.py --list          show the backups
"""
import datetime as dt
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

BASE = Path.home() / "Games/deskmon"
CONF = BASE / "settings.conf"
SOURCES = {  # name in the backup -> what to back up
    "save": BASE / "prefix/pfx/drive_c/users/steamuser/AppData/LocalLow/creaturesaint/deskmon",
    "settings.conf": CONF,
}
REQUIRED = SOURCES["save"] / "save.json"   # no backup without this (protects good backups)
KEEP = 7


def load_settings():
    """BACKUP_DIR and BACKUP_MOUNT from settings.conf (a bash file); values set in the environment win."""
    script = 'if [ -f "$1" ]; then source "$1"; fi; printf "%s\\0%s" "${BACKUP_DIR-}" "${BACKUP_MOUNT-}"'
    try:
        out = subprocess.run(["bash", "-c", script, "_", str(CONF)], capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.SubprocessError):
        out = ""
    folder, mount = (out.split("\0") + ["", ""])[:2]
    return Path(os.path.expanduser(folder)) if folder else BASE / "backups", mount


DEST, REQUIRE_MOUNT = load_settings()

CATEGORIES = {  # category -> (name of the current period, pattern of its backup names)
    "daily": (lambda d: d.strftime("%Y-%m-%d"), r"\d{4}-\d{2}-\d{2}"),
    "weekly": (lambda d: "%d-W%02d" % d.isocalendar()[:2], r"\d{4}-W\d{2}"),
    "monthly": (lambda d: d.strftime("%Y-%m"), r"\d{4}-\d{2}"),
    "yearly": (lambda d: d.strftime("%Y"), r"\d{4}"),
}


def today():
    test_date = os.environ.get("DESKMON_BACKUP_DATE")  # only for testing the rotation
    return dt.date.fromisoformat(test_date) if test_date else dt.date.today()


def notify(message):
    print(message, file=sys.stderr)
    try:
        subprocess.run(["notify-send", "-a", "Deskmon", "Deskmon backup", message],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10)
    except (OSError, subprocess.SubprocessError):
        pass


def backups(category):
    folder = DEST / category
    pattern = re.compile(CATEGORIES[category][1] + r"$")
    if not folder.is_dir():
        return []
    return sorted(p for p in folder.iterdir() if p.is_dir() and pattern.match(p.name))


def newest_backup():
    found = [b for c in CATEGORIES for b in backups(c)]
    return max(found, key=lambda p: p.stat().st_mtime) if found else None


def same_file(a, b):
    try:
        sa, sb = a.stat(), b.stat()
    except FileNotFoundError:
        return False
    return sa.st_size == sb.st_size and sa.st_mtime_ns == sb.st_mtime_ns


def link(src, dst):
    """A hard link, or a copy where the drive can't do hard links."""
    try:
        os.link(src, dst)
    except OSError:
        shutil.copy2(src, dst)


def copy_or_link(src, dst, previous):
    """Hard-link the previous backup's copy if the file is unchanged, else copy it."""
    dst.parent.mkdir(parents=True, exist_ok=True)
    if previous is not None and same_file(src, previous):
        link(previous, dst)
    else:
        shutil.copy2(src, dst)


def check_json(folder):
    """A save caught while the game was writing it would be cut off: make sure it parses."""
    for path in folder.rglob("*.json"):
        json.loads(path.read_text(encoding="utf-8-sig"))


def make_snapshot(target, previous):
    partial = target.with_name(target.name + ".partial")
    for attempt in range(1, 4):
        shutil.rmtree(partial, ignore_errors=True)
        partial.mkdir(parents=True)
        for name, src in SOURCES.items():
            if src.is_dir():
                for path in src.rglob("*"):
                    if path.is_file() and not path.is_symlink():
                        rel = Path(name) / path.relative_to(src)
                        copy_or_link(path, partial / rel, previous / rel if previous else None)
            elif src.is_file():
                copy_or_link(src, partial / name, previous / name if previous else None)
        try:
            check_json(partial)
            break
        except ValueError:
            if attempt == 3:
                shutil.rmtree(partial, ignore_errors=True)
                raise RuntimeError("the save file could not be read 3 times in a row (was the game writing it?)")
            time.sleep(5)
    if target.exists():
        old = target.with_name(target.name + ".old")
        shutil.rmtree(old, ignore_errors=True)
        target.rename(old)
        partial.rename(target)
        shutil.rmtree(old, ignore_errors=True)
    else:
        partial.rename(target)
    os.utime(target)  # mtime = when this backup was made


def link_copy(src, target):
    """A backup in another category that is identical to src: hard links only."""
    partial = target.with_name(target.name + ".partial")
    shutil.rmtree(partial, ignore_errors=True)
    shutil.copytree(src, partial, copy_function=link)
    partial.rename(target)
    os.utime(target)


def prune(category):
    for old in backups(category)[:-KEEP]:
        shutil.rmtree(old)
        print(f"  deleted old {category} backup {old.name}")
    for leftover in (DEST / category).glob("*.partial"):
        shutil.rmtree(leftover, ignore_errors=True)


def run(force):
    if REQUIRE_MOUNT and not os.path.ismount(REQUIRE_MOUNT):
        raise RuntimeError(f"{REQUIRE_MOUNT} is not mounted, no backup made")
    if not REQUIRED.is_file():
        raise RuntimeError(f"{REQUIRED} not found, no backup made")

    day = today()
    daily_name = CATEGORIES["daily"][0](day)
    daily = DEST / "daily" / daily_name
    if not daily.exists() or force:
        make_snapshot(daily, newest_backup())
        print(f"daily backup {daily_name} made")
    else:
        print(f"daily backup {daily_name} already exists")

    for category in ("weekly", "monthly", "yearly"):
        name = CATEGORIES[category][0](day)
        target = DEST / category / name
        if not target.exists():
            target.parent.mkdir(parents=True, exist_ok=True)
            link_copy(daily, target)
            print(f"{category} backup {name} made")
    for category in CATEGORIES:
        prune(category)


def list_backups():
    for category in CATEGORIES:
        names = [b.name for b in backups(category)]
        print(f"{category:<8} {len(names)}/{KEEP}  {', '.join(names) or '-'}")
    print(f"\nin {DEST}")


def main():
    arg = sys.argv[1] if len(sys.argv) > 1 else ""
    if arg in ("-h", "--help") or len(sys.argv) > 2:
        print(__doc__)
        return 0
    try:
        if arg == "--list":
            list_backups()
        elif arg in ("", "--force"):
            run(force=arg == "--force")
        else:
            print(__doc__)
            return 2
    except (RuntimeError, OSError) as e:
        notify(f"Backup failed: {e}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
