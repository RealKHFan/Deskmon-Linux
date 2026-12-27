#!/usr/bin/env bash
# Deskmon for Linux - installer
# Copies the scripts to ~/Games/deskmon, creates your settings and an app menu entry.
# Safe to run again after updating the scripts: your settings are kept.
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEST="$HOME/Games/deskmon"
CONF="$DEST/settings.conf"
APPS="$HOME/.local/share/applications"

echo "== Deskmon for Linux: installer =="

if ! command -v python3 >/dev/null; then
  echo "python3 is required but not installed." >&2
  exit 1
fi

mkdir -p "$DEST"
for f in deskmon.sh deskmon-linux-patch.py deskmon-monitors.py deskmon-backup.py deskmon-window-rule.sh uninstall.sh; do
  install -m 755 "$SRC/$f" "$DEST/$f"
done
echo "Scripts installed to $DEST"

# ---- settings (only asked the first time) ----
if [[ -f "$CONF" ]]; then
  echo "Keeping your existing settings ($CONF)"
  if ! grep -q MONITOR_NAME "$CONF"; then
    echo "Tip: add MONITOR_NAME (see the README) so Deskmon always finds its monitor."
  fi
  if ! grep -q BACKUP_DIR "$CONF"; then
    echo "Save backups go to $DEST/backups. To use another drive, add BACKUP_DIR (see the README)."
  fi
else
  W=1024; H=600; MON=2; NAME=""
  BDIR="$HOME/Games/deskmon/backups"; BMOUNT=""
  if [[ -t 0 ]]; then
    if list=$(python3 -I "$DEST/deskmon-monitors.py" 2>/dev/null) && [[ -n "$list" ]]; then
      echo
      echo "Your monitors (number = how Proton counts them right now):"
      sed 's/^/  /' <<<"$list"
      read -rp "Which monitor should Deskmon live on? (name, e.g. DP-2): " pick
      if num=$(python3 -I "$DEST/deskmon-monitors.py" --index "$pick" 2>/dev/null); then
        NAME="$pick"; MON="$num"
        read -r W H < <(python3 -I "$DEST/deskmon-monitors.py" --size "$pick")
      else
        echo "Monitor '$pick' not found, asking manually."
      fi
    fi
    if [[ -z "$NAME" ]]; then
      read -rp "Width of that monitor in pixels [$W]: " x;  [[ $x =~ ^[0-9]+$ ]] && W=$x
      read -rp "Height of that monitor in pixels [$H]: " x; [[ $x =~ ^[0-9]+$ ]] && H=$x
      echo "Proton numbers monitors like Windows: your primary monitor is 1, the others 2, 3, ..."
      read -rp "Monitor number for Deskmon [$MON] (you can test others later): " x
      [[ $x =~ ^[0-9]+$ ]] && MON=$x
    fi
    echo
    echo "Your save gets backed up on the first start of each day. Another drive is safest."
    read -rp "Folder for the backups [$BDIR]: " x
    if [[ -n "$x" ]]; then BDIR="${x/#\~/$HOME}"; fi
    if [[ "$BDIR" != "$HOME"/* ]]; then
      # remember the drive, so no backup is written while it isn't mounted
      BMOUNT=$(python3 -c 'import os, sys
p = os.path.abspath(sys.argv[1])
while not os.path.exists(p): p = os.path.dirname(p)
while not os.path.ismount(p): p = os.path.dirname(p)
print("" if p == "/" else p)' "$BDIR")
    fi
  else
    echo "No terminal input, using defaults (edit $CONF later)."
  fi

  cat > "$CONF" <<CONF_EOF
# Deskmon settings. Only change the value after ":-"
# Example: to use monitor DP-1 change  MONITOR_NAME="\${MONITOR_NAME:-DP-2}"  into  MONITOR_NAME="\${MONITOR_NAME:-DP-1}"

# Resolution of the monitor Deskmon lives on
WIN_W="\${WIN_W:-$W}"
WIN_H="\${WIN_H:-$H}"

# Monitor name, as ~/Games/deskmon/deskmon.sh --monitors shows it. Deskmon looks up
# its number by this name on every start, because the numbers can change.
MONITOR_NAME="\${MONITOR_NAME:-$NAME}"

# Monitor number (Windows numbering: primary = 1, then 2, 3, ...).
# Only used when MONITOR_NAME is empty or that monitor isn't connected.
MONITOR="\${MONITOR:-$MON}"

# colorkey = see-through background, solid = black background (fallback)
MODE="\${MODE:-colorkey}"

# 1 = start Deskmon again by itself when it crashes, 0 = don't
AUTO_RESTART="\${AUTO_RESTART:-1}"

# Save backups on the first start of each day: 1 = on, 0 = off
BACKUPS="\${BACKUPS:-1}"
# Folder for the backups (another drive is safest)
BACKUP_DIR="\${BACKUP_DIR:-$BDIR}"
# No backup is made while this drive isn't mounted (empty = no check)
BACKUP_MOUNT="\${BACKUP_MOUNT:-$BMOUNT}"
CONF_EOF
  echo "Settings saved to $CONF"
fi

# ---- app menu entry ----
mkdir -p "$APPS"
cat > "$APPS/deskmon.desktop" <<DESK_EOF
[Desktop Entry]
Name=Deskmon
Comment=Pokémon desktop pet (Linux launcher)
Exec=$DEST/deskmon.sh
Icon=applications-games
Terminal=false
Type=Application
Categories=Game;
DESK_EOF
cat > "$APPS/deskmon-close.desktop" <<DESK_EOF
[Desktop Entry]
Name=Close Deskmon
Comment=Close Deskmon right away (for when it is stuck)
Exec=$DEST/deskmon.sh --stop
Icon=process-stop
Terminal=false
Type=Application
Categories=Game;
DESK_EOF
command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
echo "App menu entries created (search for 'Deskmon' and 'Close Deskmon')."

if [[ -t 0 ]]; then
  read -rp "Start Deskmon automatically when you log in? [y/N]: " x
  if [[ $x =~ ^[Yy] ]]; then
    mkdir -p "$HOME/.config/autostart"
    cp "$APPS/deskmon.desktop" "$HOME/.config/autostart/"
    echo "Autostart enabled."
  fi
fi

cat <<'DONE'

Done! Next steps:
  1. Download Deskmon (Windows zip) from https://creaturesaint.itch.io/deskmon
     and leave it in your Downloads folder.
  2. First start from a terminal:   ~/Games/deskmon/deskmon.sh
  3. KDE Plasma only: while Deskmon runs, run
       ~/Games/deskmon/deskmon-window-rule.sh
     and click the Deskmon window (keeps it on top, hides it from the taskbar).

Your save is backed up on the first start of each day (settings.conf: BACKUP_DIR).
DONE
