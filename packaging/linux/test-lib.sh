# test-lib.sh - what the package tests share. Source it.
fail=0 xvfb='' W=''
export DISPLAY=:${DISPLAY_NUMBER:-9}
until_true() { # <seconds> <command...>
  local end=$(($(date +%s) + $1)); shift
  until "$@"; do [ "$(date +%s)" -lt $end ] || return 1; sleep 0.1; done
}
check() { # <what> <command...>
  local what=$1; shift
  if until_true 6 "$@"; then echo "ok: $what"; else echo "FAILED: $what ($*)"; fail=1; fi
}
need_x() { # the virtual screen and the tools that look at it
  if command -v apt-get > /dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq && apt-get install -y -qq --no-install-recommends xvfb xdotool x11-utils imagemagick "$@" > /dev/null
  else
    dnf install -y -q xorg-x11-server-Xvfb xdotool xprop xwininfo xdpyinfo ImageMagick "$@" > /dev/null
  fi
  Xvfb $DISPLAY -screen 0 1366x768x24 > /dev/null 2>&1 & xvfb=$!
  until_true 10 xdpyinfo > /dev/null 2>&1
}
find_window() { W=$(xdotool search --onlyvisible --class SolidCraft98 2> /dev/null | tail -1); [ -n "$W" ]; }
no_window() { ! find_window; }
focus() { # past the splash, and ready for keys
  until_true 15 find_window || { echo "FAILED: no window"; exit 1; }
  sleep 2.5; xdotool mousemove 600 300 windowfocus "$W"; sleep 0.3
}
keys() { local k; for k in "$@"; do xdotool key "$k"; sleep 0.4; done; }
picture() { import -window root "$1"; }
