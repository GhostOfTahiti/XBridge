#!/bin/zsh
# Keep this open in Terminal while an agent works on XBridge. It builds, tests and opens the app when the agent asks,
# and writes what happened to dev.log. It only knows the words below. Close the window to stop it.
#   build · test · relay · install · quit · picture <page> · import (hands over $XBRIDGE_BUILD/notes) · read <post> · find <words>
here="${0:A:h:h}"; [[ -f "$here/.local.env" ]] && source "$here/.local.env"; export XBRIDGE_BUILD="${XBRIDGE_BUILD:-$here/.build}"
out="$XBRIDGE_BUILD"; app=/Applications/XBridge.app/Contents/MacOS/XBridge; mkdir -p "$out/pictures" "$out/notes"; cd "$here"
# Only one of these at a time.
zmodload zsh/system; : >> "$out/lock"; zsystem flock -t 0 "$out/lock" 2>/dev/null || { print "The workshop is already open in another window."; exit 1 }
"$here/scripts/signing.sh"
print "\nThe XBridge workshop is open. You can leave this window alone."; last="$(cat "$out/ask" 2>/dev/null)"; print -n ready > "$out/done"
while sleep 0.4; do
  now="$(cat "$out/ask" 2>/dev/null)"; [[ -z "$now" || "$now" == "$last" ]] && continue
  last="$now"; w=(${=now}); print "$(date +%H:%M:%S)  ${w[2,-1]}"
  { case "$w[2]" in
      build) "$here/scripts/build.sh" ;;
      test) "$here/scripts/build.sh" test ;;
      install) "$here/scripts/build.sh" install ;;
      relay) node --test relay/test.mjs ;;
      quit) osascript -e 'tell application id "com.inakhiya.xbridge" to quit' ;;
      picture) p="${w[3]//[^a-z]/}"; f="$out/pictures/$p.png"; rm -f "$f"; "$app" demo "$p" "$f"; ls -la "$f" ;;
      import) d="$HOME/Library/Application Support/XBridge Library/Inbox"; mkdir -p "$d"; for n in "$out"/notes/*.json(N); do mv "$n" "$d/"; done; print "Handed over." ;;
      read|find) "$app" "$w[2]" "${(j: :)w[3,-1]}" ;;
      *) print "I don't know that word." ;;
    esac; print "exit $?" } > "$out/dev.log" 2>&1
  print -n "$w[1]" > "$out/done"
done
