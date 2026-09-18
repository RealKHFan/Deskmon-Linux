#!/usr/bin/env bash
# Creates a KWin rule that keeps Deskmon above other windows and out of the
# taskbar / Alt+Tab. Start Deskmon first, run this, then click the Deskmon window.
set -euo pipefail

echo "Click the Deskmon window now..."
info=$(dbus-send --session --print-reply --dest=org.kde.KWin /KWin org.kde.KWin.queryWindowInfo)
get() {  # extract a string value from the dbus reply
  python3 -c '
import re, sys
key, text = sys.argv[1], sys.stdin.read()
m = re.search(r"string \"" + re.escape(key) + r"\"\s*variant\s*string \"([^\"]*)\"", text)
print(m.group(1) if m else "")' "$1" <<<"$info"
}
CLASS=$(get resourceClass)
TITLE=$(get caption)
echo "Detected: class='$CLASS' title='$TITLE'"
if [[ -z "$CLASS" ]]; then
  echo "Could not read the window class." >&2
  exit 1
fi

RC=kwinrulesrc
G=deskmon-strip
k() { kwriteconfig6 --file "$RC" --group "$G" --key "$1" "$2"; }
del() { kwriteconfig6 --file "$RC" --group "$G" --key "$1" --delete; }

# remove placement keys from older versions of this rule (the game places itself now)
for key in position positionrule size sizerule fullscreen fullscreenrule noborder noborderrule; do del "$key"; done

k Description  "Deskmon"
k wmclass      "$CLASS"
k wmclassmatch 1          # exact
k title        "$TITLE"
k titlematch   1          # exact, so other Proton games with the same class aren't affected
k above        true;  k aboverule        2
k skiptaskbar  true;  k skiptaskbarrule  2
k skippager    true;  k skippagerrule    2
k skipswitcher true;  k skipswitcherrule 2

rules=$(kreadconfig6 --file "$RC" --group General --key rules)
if [[ ",$rules," != *",$G,"* ]]; then
  rules="${rules:+$rules,}$G"
  kwriteconfig6 --file "$RC" --group General --key rules "$rules"
  kwriteconfig6 --file "$RC" --group General --key count "$(tr ',' '\n' <<<"$rules" | grep -c .)"
fi

dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure
echo "Rule installed."
