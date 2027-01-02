#!/bin/bash
# The real window under a window manager: name and icon, a size that fits the
# screen, resizing, maximizing, and coming back where it was.
# Needs Xvfb, openbox, xdotool, and x11-utils. Usage: tests/window.sh [build/sc98]
cd "$(dirname "$0")/.."
exe=$(readlink -f "${1:-build/sc98}")
home=$(mktemp -d); fail=0; app=
export HOME=$home DISPLAY=:${DISPLAY_NUMBER:-17}
unset XDG_CONFIG_HOME WAYLAND_DISPLAY
Xvfb $DISPLAY -screen 0 1600x1000x24 > /dev/null 2>&1 & xvfb=$!
trap 'kill $app $xvfb 2> /dev/null; rm -rf "$home"' EXIT
set=$home/.config/solidcraft98/settings.ini

until_true() { # <seconds> <command...>
  local end=$(($(date +%s) + $1)); shift
  until "$@"; do [ "$(date +%s)" -lt $end ] || return 1; sleep 0.1; done
}
check() { # <what> <command...>
  local what=$1; shift
  if until_true 5 "$@"; then echo "ok: $what"; else echo "FAILED: $what ($*)"; fail=1; fi
}
managed() { xprop -root _NET_SUPPORTING_WM_CHECK 2> /dev/null | grep -q 'window id'; }
find_window() { W=$(xdotool search --onlyvisible --class SolidCraft98 2> /dev/null | tail -1); [ -n "$W" ]; }
size_is() { [ "$(xwininfo -id "$W" | awk '/Width:|Height:/ {printf "%s ", $2}')" = "$1 $2 " ]; }
saved() { grep -qx "$1" "$set" 2> /dev/null; }
prop() { xprop -id "$W" "$1" | grep -q -- "$2"; }
gone() { ! kill -0 "$app" 2> /dev/null; }
start() {
  "$exe" "$@" > /dev/null 2>&1 & app=$!
  until_true 15 find_window || { echo "FAILED: no window"; exit 1; }
}
title_bar() { # double-click the title bar
  local x y; x=$(xwininfo -id "$W" | awk '/Absolute upper-left X/ {print $4}'); y=$(xwininfo -id "$W" | awk '/Absolute upper-left Y/ {print $4}')
  xdotool mousemove $((x + 300)) $((y - 8)) click --repeat 2 --delay 80 1
}

until_true 10 xdpyinfo > /dev/null 2>&1
fc-cache > /dev/null 2>&1      # or the window manager's first title bar waits for it
openbox > /dev/null 2>&1 &
check "a window manager runs" until_true 10 managed
start
check "class for the dock" prop WM_CLASS '"solidcraft98", "SolidCraft98"'
check "an icon of ours" prop _NET_WM_ICON 'Icon (128 x 128)'
check "landscape, 1280 x 800" size_is 1280 800
sleep 2    # past the splash
xdotool windowsize "$W" 1000 700 && check "takes a new size" size_is 1000 700
check "remembers the size" saved window.width=1000
xdotool windowmove "$W" 210 130; check "remembers the place" saved window.x=210
xdotool mousemove 600 400; xdotool key r; sleep 0.4; xdotool key Escape; sleep 0.3
title_bar; check "maximizes" prop _NET_WM_STATE MAXIMIZED
check "remembers that it's maximized" saved window.maximized=1
check "keeps the size from before" saved window.width=1000
xdotool key alt+f; sleep 0.3; xdotool key x; check "File, Exit ends it" gone
start; check "starts maximized again" prop _NET_WM_STATE MAXIMIZED
sleep 2; title_bar; check "goes back to its size" size_is 1000 700
check "and remembers that" saved window.maximized=0
xdotool key alt+f; sleep 0.3; xdotool key x; check "ends again" gone
before=$(cat "$set")
start --size 800x600; check "--size gives that size" size_is 800 600; sleep 2
xdotool windowclose "$W" 2> /dev/null; kill $app 2> /dev/null; wait $app 2> /dev/null
[ "$before" = "$(cat "$set")" ] && echo "ok: --size changes no settings" || { echo "FAILED: --size changed the settings"; fail=1; }
exit $fail
