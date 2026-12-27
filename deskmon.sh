#!/usr/bin/env bash
# Deskmon launcher for Linux (Proton)
# - installs the newest deskmon zip/folder from your Downloads folder
# - patches it for Linux (deskmon-linux-patch.py)
# - backs up your save before the game starts (deskmon-backup.py, first start of each day)
# - starts it with Proton on the chosen monitor, and restarts it if it crashes
#
#   deskmon.sh             start Deskmon
#   deskmon.sh --monitors  list monitors with the number Proton gives them
#   deskmon.sh --stop      close Deskmon right away, without restarting it
set -euo pipefail

BASE="$HOME/Games/deskmon"
# Settings live in settings.conf (created by install.sh, kept when you update).
# Values given on the command line win, e.g.:  MONITOR=3 ~/Games/deskmon/deskmon.sh
if [[ -f "$BASE/settings.conf" ]]; then source "$BASE/settings.conf"; fi
WIN_W="${WIN_W:-1024}"      # resolution of the monitor Deskmon lives on
WIN_H="${WIN_H:-600}"
MONITOR_NAME="${MONITOR_NAME:-}"  # monitor name, e.g. DP-2 (see --monitors); wins over MONITOR
MONITOR="${MONITOR:-2}"     # Windows-style monitor number: primary = 1, then 2, 3, ...
MODE="${MODE:-colorkey}"    # colorkey = see-through background, solid = black background
AUTO_RESTART="${AUTO_RESTART:-1}"  # 1 = start Deskmon again when it crashes
BACKUPS="${BACKUPS:-1}"     # 1 = back up the save on the first start of each day (where: BACKUP_DIR)
DOWNLOADS="$(xdg-user-dir DOWNLOAD 2>/dev/null || echo "$HOME/Downloads")"
KEEP_BUILDS=3

monitors() { python3 -I "$BASE/deskmon-monitors.py" "$@"; }

case "${1:-}" in
  --monitors)
    monitors
    exit
    ;;
  --stop)
    touch "$BASE/.stop"
    pkill -f 'deskmon\.exe' || true
    exit 0
    ;;
esac

# Only one launcher at a time (a second click on the app does nothing)
exec 9>"$BASE/.lock"
if ! flock -n 9; then
  echo "Deskmon is already running."
  exit 0
fi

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

# 6) Back up the save before playing (first start of each day)
if [[ "$BACKUPS" == 1 && -f "$BASE/deskmon-backup.py" ]]; then
  python3 -I "$BASE/deskmon-backup.py" 9>&- || echo "Backup failed, starting Deskmon anyway." >&2
fi

# 7) Launch borderless-fullscreen on the chosen monitor
export STEAM_COMPAT_CLIENT_INSTALL_PATH="$STEAM"
export STEAM_COMPAT_DATA_PATH="$PREFIX"
export SteamGameId=deskmon
cd "$BASE/current"

# Proton's monitor numbers can change while the computer runs (for example when a
# monitor is switched off and on again), so look the number up by name every start.
pick_monitor() {  # $1 = seconds to wait for the monitor to be connected
  local waited=0 number
  if [[ -z "$MONITOR_NAME" ]]; then echo "$MONITOR"; return 0; fi
  while true; do
    if number=$(monitors --index "$MONITOR_NAME" 2>/dev/null); then echo "$number"; return 0; fi
    (( waited >= $1 )) && break
    sleep 2; waited=$((waited + 2))
  done
  return 1
}

notify() {
  echo "$1" >&2
  command -v notify-send >/dev/null && notify-send -a Deskmon "Deskmon" "$1" 2>/dev/null || true
}

rm -f "$BASE/.stop"
crashes=()
first=1
while true; do
  label="${MONITOR_NAME:+ ($MONITOR_NAME)}"
  if ! mon=$(pick_monitor $(( first ? 30 : 120 ))); then
    if (( first )); then
      notify "Monitor $MONITOR_NAME not found, starting on monitor $MONITOR instead."
      mon="$MONITOR"; label=""
    else
      notify "Monitor $MONITOR_NAME did not come back, Deskmon was not restarted."
      break
    fi
  fi
  echo "Starting Deskmon on monitor $mon$label"

  set +e
  "$PROTON" run "$BASE/current/deskmon.exe" \
    -screen-width "$WIN_W" -screen-height "$WIN_H" \
    -screen-fullscreen 1 -window-mode borderless -monitor "$mon" 9>&-
  rc=$?
  set -e

  # QUIT in the game exits with 0; deskmon.sh --stop leaves a .stop file
  if [[ -f "$BASE/.stop" ]]; then rm -f "$BASE/.stop"; break; fi
  (( rc == 0 )) && break
  [[ "$AUTO_RESTART" == 1 ]] || break

  now=$(date +%s)
  recent=()
  for t in "${crashes[@]}"; do (( now - t < 120 )) && recent+=("$t"); done
  crashes=("${recent[@]}" "$now")
  if (( ${#crashes[@]} >= 3 )); then
    notify "Deskmon crashed 3 times in 2 minutes, giving up. Start it again from the app menu."
    break
  fi
  echo "Deskmon stopped unexpectedly (exit code $rc), restarting it..."
  first=0
  sleep 5   # let a monitor that just reconnected settle
done
