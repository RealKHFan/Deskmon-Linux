#!/usr/bin/env bash
# Deskmon launcher for Linux (Proton)
# - installs the newest deskmon zip/folder from your Downloads folder
# - patches it for Linux (deskmon-linux-patch.py)
# - starts it with Proton on the chosen monitor
set -euo pipefail

BASE="$HOME/Games/deskmon"
# Settings live in settings.conf (created by install.sh, kept when you update).
# Values given on the command line win, e.g.:  MONITOR=3 ~/Games/deskmon/deskmon.sh
if [[ -f "$BASE/settings.conf" ]]; then source "$BASE/settings.conf"; fi
WIN_W="${WIN_W:-1024}"      # resolution of the monitor Deskmon lives on
WIN_H="${WIN_H:-600}"
MONITOR="${MONITOR:-2}"     # Windows-style monitor number: primary = 1, then 2, 3, ...
MODE="${MODE:-colorkey}"    # colorkey = see-through background, solid = black background
DOWNLOADS="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"
KEEP_BUILDS=3

PREFIX="$BASE/prefix"
mkdir -p "$BASE/builds" "$PREFIX"

# 1) Newest deskmon download (zip or extracted folder) that really contains deskmon.exe
has_exe() {
  if [[ -d "$1" ]]; then
    [[ -n "$(find "$1" -maxdepth 3 -iname deskmon.exe -print -quit)" ]]
  else
    python3 -c 'import sys, zipfile
names = zipfile.ZipFile(sys.argv[1]).namelist()
sys.exit(0 if any(n.lower().endswith("deskmon.exe") for n in names) else 1)' "$1" 2>/dev/null
  fi
}
newest=""
while IFS= read -r cand; do
  if has_exe "$cand"; then newest="$cand"; break; fi
done < <(find "$DOWNLOADS" -maxdepth 1 \
          \( \( -iname 'deskmon*.zip' -type f \) -o \( -iname 'deskmon*' -type d \) \) \
          -printf '%T@ %p\n' 2>/dev/null | sort -nr | cut -d' ' -f2-)

# 2) Install it if this exact download is new
if [[ -n "$newest" ]]; then
  name="$(basename "$newest" .zip)_$(stat -c %Y "$newest")"
  target="$BASE/builds/$name"
  if [[ ! -d "$target" ]]; then
    echo "Installing new build: $newest"
    mkdir -p "$target"
    if [[ -f "$newest" ]]; then
      python3 -m zipfile -e "$newest" "$target"
    else
      cp -a "$newest/." "$target/"
    fi
    exe=$(find "$target" -maxdepth 3 -iname 'deskmon.exe' | head -n1 || true)
    if [[ -z "$exe" ]]; then
      echo "No deskmon.exe found in $newest" >&2
      rm -rf "$target"
    else
      ln -sfn "$(dirname "$exe")" "$BASE/current"
      ls -1dt "$BASE"/builds/*/ 2>/dev/null | tail -n +$((KEEP_BUILDS + 1)) | xargs -r rm -rf
    fi
  fi
fi

if [[ ! -f "$BASE/current/deskmon.exe" ]]; then
  echo "No deskmon build installed. Put the itch.io zip in $DOWNLOADS and run again." >&2
  exit 1
fi

# 3) Find Steam (native, ~/.steam or Flatpak). Override with STEAM_DIR=/path/to/Steam
STEAM="${STEAM_DIR:-}"
if [[ -z "$STEAM" ]]; then
  for d in "$HOME/.local/share/Steam" "$HOME/.steam/steam" \
           "$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam"; do
    if [[ -d "$d/steamapps" ]]; then STEAM="$d"; break; fi
  done
fi
if [[ -z "$STEAM" ]]; then
  echo "Steam not found. Set STEAM_DIR=/path/to/Steam" >&2
  exit 1
fi

# 4) Find Proton in all Steam libraries. Override with PROTON=/path/to/proton
find_proton() {
  local libs=("$STEAM") p=""
  local vdf="$STEAM/steamapps/libraryfolders.vdf"
  if [[ -f "$vdf" ]]; then
    while IFS= read -r l; do libs+=("$l"); done \
      < <(sed -n 's/.*"path"[[:space:]]*"\(.*\)".*/\1/p' "$vdf")
  fi
  for l in "${libs[@]}"; do   # 1st choice: Proton Experimental (what this was tested with)
    [[ -x "$l/steamapps/common/Proton - Experimental/proton" ]] && { echo "$l/steamapps/common/Proton - Experimental/proton"; return; }
  done
  p=$(ls -d "$STEAM"/compatibilitytools.d/GE-Proton*/proton 2>/dev/null | sort -V | tail -n1 || true)
  [[ -n "$p" ]] && { echo "$p"; return; }
  for l in "${libs[@]}"; do ls -d "$l"/steamapps/common/Proton*/proton 2>/dev/null || true; done | sort -V | tail -n1
}
PROTON="${PROTON:-$(find_proton)}"
if [[ -z "$PROTON" || ! -x "$PROTON" ]]; then
  echo "No Proton found. In Steam: Library -> Tools -> install 'Proton Experimental'." >&2
  exit 1
fi

# 5) Patch for Linux (safe to run every time)
python3 "$BASE/deskmon-linux-patch.py" "$BASE/current/deskmon_Data/Managed/Assembly-CSharp.dll" "$MODE" || true

# 6) Launch borderless-fullscreen on the chosen monitor
export STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM"
export STEAM_COMPAT_DATA_PATH="$PREFIX"
export SteamGameId=deskmon
cd "$BASE/current"
exec "$PROTON" run "$BASE/current/deskmon.exe" \
  -screen-width "$WIN_W" -screen-height "$WIN_H" \
  -screen-fullscreen 1 -window-mode borderless -monitor "$MONITOR"
