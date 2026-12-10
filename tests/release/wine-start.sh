#!/bin/bash
# start.sh <dir> <exe> <shotname>: starts it under Wine, opens About and Four View, screenshots.
export WINEDEBUG=-all WINEPREFIX=/tmp/wp DISPLAY=:9
Xvfb :9 -screen 0 1024x768x24 >/dev/null 2>&1 &
sleep 2; wineboot -i >/dev/null 2>&1
cd "$1"
wine explorer /desktop=sc98,1024x768 "$2" /REMOTE >/dev/null 2>&1 &
for i in $(seq 90); do (exec 3<>/dev/tcp/127.0.0.1/9898) 2>/dev/null && break; sleep 1; done
exec 3<>/dev/tcp/127.0.0.1/9898 || { echo "NO REMOTE: it did not start"; import -window root "/d/shots/$3-fail.png"; exit 1; }
say(){ printf '%s\r\n' "$1" >&3; while IFS= read -r l <&3; do l=${l%$'\r'}; [ "$l" = "." ] && break; echo "$l"; done; }
say "wait 3000" >/dev/null
say "menu Help > About SolidCraft 98..." >/dev/null
say "wait 1500" >/dev/null
say "look" | grep -i -E "version|build" | head -3
import -window root "/d/shots/$3-about.png"
say "key esc" >/dev/null
say "menu View > Four View" >/dev/null
say "wait 2000" >/dev/null
say "look" | grep -E "four panes|Status bar"
import -window root "/d/shots/$3-fourview.png"
