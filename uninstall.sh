#!/usr/bin/env bash
# Deskmon for Linux - uninstaller
#   uninstall.sh        removes the launcher, menu entry and KDE rule; keeps game builds and your save
#   uninstall.sh --all  removes everything in ~/Games/deskmon, INCLUDING YOUR SAVE
#                       (and backups, if BACKUP_DIR is inside it; backups elsewhere are kept)
set -euo pipefail
DEST="$HOME/Games/deskmon"

touch "$DEST/.stop" 2>/dev/null || true   # keeps a running launcher from restarting it
pkill -f 'deskmon\.exe' 2>/dev/null || true
rm -f "$HOME/.local/share/applications/deskmon.desktop" "$HOME/.local/share/applications/deskmon-close.desktop" \
      "$HOME/.config/autostart/deskmon.desktop"

# remove the KDE window rule from the active rules list
if command -v kreadconfig6 >/dev/null && command -v kwriteconfig6 >/dev/null; then
  rules=$(kreadconfig6 --file kwinrulesrc --group General --key rules)
  if [[ ",$rules," == *",deskmon-strip,"* ]]; then
    rules=$(tr ',' '\n' <<<"$rules" | grep -vx 'deskmon-strip' | paste -sd, - || true)
    kwriteconfig6 --file kwinrulesrc --group General --key rules "$rules"
    kwriteconfig6 --file kwinrulesrc --group General --key count "$(tr ',' '\n' <<<"$rules" | grep -c . || true)"
    dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null || true
    echo "KDE window rule removed."
  fi
fi

if [[ "${1:-}" == "--all" ]]; then
  rm -rf "$DEST"
  echo "Removed $DEST completely (including your save and any backups inside it)."
else
  rm -f "$DEST"/deskmon.sh "$DEST"/deskmon-linux-patch.py "$DEST"/deskmon-monitors.py "$DEST"/deskmon-backup.py \
        "$DEST"/deskmon-window-rule.sh "$DEST"/uninstall.sh
  echo "Launcher removed. Game builds, settings, your save and its backups are still there."
  echo "Run with --all to remove those too."
fi
