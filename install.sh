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
for f in deskmon.sh deskmon-linux-patch.py deskmon-window-rule.sh uninstall.sh; do
  install -m 755 "$SRC/$f" "$DEST/$f"
done
echo "Scripts installed to $DEST"

# ---- settings (only asked the first time) ----
if [[ -f "$CONF" ]]; then
  echo "Keeping your existing settings ($CONF)"
else
  W=1024; H=600; MON=2
  if [[ -t 0 ]]; then
    detected=""
    if command -v kscreen-doctor >/dev/null; then
      mons=$(kscreen-doctor -j 2>/dev/null | python3 -c '
import json, sys
for o in json.load(sys.stdin).get("outputs", []):
    if not o.get("enabled", True) or not o.get("connected", True):
        continue
    w, h = o["size"]["width"], o["size"]["height"]
    if o.get("rotation", 1) in (2, 8):
        w, h = h, w
    print(o["name"], w, h, 1 if o.get("priority") == 1 else 0)' 2>/dev/null || true)
      if [[ -n "$mons" ]]; then
        echo
        echo "Your monitors:"
        while read -r n w h p; do
          echo "  $n  ${w}x${h}$([[ $p == 1 ]] && echo '  (primary)')"
        done <<<"$mons"
        read -rp "Which monitor should Deskmon live on? (name, e.g. DP-2): " pick
        line=$(awk -v n="$pick" '$1==n' <<<"$mons")
        if [[ -n "$line" ]]; then
          read -r _ W H p <<<"$line"
          [[ $p == 1 ]] && MON=1
          detected=1
        else
          echo "Monitor '$pick' not found, asking manually."
        fi
      fi
    fi
    if [[ -z "$detected" ]]; then
      read -rp "Width of that monitor in pixels [$W]: " x;  [[ $x =~ ^[0-9]+$ ]] && W=$x
      read -rp "Height of that monitor in pixels [$H]: " x; [[ $x =~ ^[0-9]+$ ]] && H=$x
    fi
    echo
    echo "Proton numbers monitors like Windows: your primary monitor is 1, the others 2, 3, ..."
    read -rp "Monitor number for Deskmon [$MON] (you can test others later): " x
    [[ $x =~ ^[0-9]+$ ]] && MON=$x
  else
    echo "No terminal input, using defaults (edit $CONF later)."
  fi

  cat > "$CONF" <<CONF_EOF
# Deskmon settings. Only change the value after ":-"
# Example: for monitor 3 change  MONITOR="\${MONITOR:-2}"  into  MONITOR="\${MONITOR:-3}"

# Resolution of the monitor Deskmon lives on
WIN_W="\${WIN_W:-$W}"
WIN_H="\${WIN_H:-$H}"

# Monitor number (Windows numbering): primary = 1, then 2, 3, ...
MONITOR="\${MONITOR:-$MON}"

# colorkey = see-through background, solid = black background (fallback)
MODE="\${MODE:-colorkey}"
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
command -v kbuildsycoca6 >/dev/null && kbuildsycoca6 >/dev/null 2>&1 || true
echo "App menu entry created (search for 'Deskmon')."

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
DONE
