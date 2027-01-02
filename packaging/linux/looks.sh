#!/bin/bash
# Pictures of the installed program on an XFCE desktop, light and dark, for a
# person to look at. Run it in a debian:stable container:
#   looks.sh <.deb> <picture folder>
# The program is started from the applications menu, on an empty account, and
# used with every default accepted. A step that doesn't work fails.
set -u
deb=$(readlink -f "$1"); mkdir -p "$2"; pictures=$(cd "$2" && pwd)
. "$(dirname "$0")/test-lib.sh"
need_x ca-certificates xfce4-session xfce4-panel xfwm4 xfce4-settings xfconf dbus-x11 \
  x11-xserver-utils greybird-gtk-theme gnome-themes-extra adwaita-icon-theme fonts-dejavu-core
apt-get install -y -qq "$deb" > /dev/null || exit 1
fc-cache

desktop() { # <light|dark>, inside its own session bus
  local look=$1 theme=Adwaita frame=Greybird dark=false
  [ "$look" = light ] || { theme=Adwaita-dark; frame=Greybird-dark; dark=true; }
  export HOME=$(mktemp -d); export XDG_RUNTIME_DIR=$HOME/run; mkdir -m 700 "$XDG_RUNTIME_DIR"
  xfconf-query -c xsettings -p /Net/ThemeName -n -t string -s $theme
  xfconf-query -c xsettings -p /Net/IconThemeName -n -t string -s Adwaita
  xfconf-query -c xfwm4 -p /general/theme -n -t string -s $frame
  xfconf-query -c xfwm4 -p /general/use_compositing -n -t bool -s false
  xfsettingsd > /dev/null 2>&1 &
  xfwm4 > /dev/null 2>&1 &
  until_true 10 sh -c "xprop -root _NET_SUPPORTING_WM_CHECK | grep -q 'window id'"
  xsetroot -solid "$([ "$look" = light ] && echo '#3f9a9a' || echo '#0b3b3b')"
  xfce4-panel > /dev/null 2>&1 &
  until_true 10 sh -c "xdotool search --onlyvisible --class xfce4-panel > /dev/null"
  sleep 1.5
  # not before: on its first start the panel chooses a color itself
  xfconf-query -c xfce4-panel -p /panels/dark-mode -n -t bool -s $dark
  sleep 1

  # From the end: Log Out, About Xfce (if it's there), System, Graphics. Our
  # program is the last one in Graphics.
  xfce4-popup-applicationsmenu; sleep 1
  [ ! -f /usr/share/applications/xfce4-about.desktop ] || keys Up
  keys Up Up Up Right End; sleep 0.5
  picture "$pictures/$look-1-menu.png"
  xdotool key Return
  until_true 10 find_window || { echo "FAILED: $look: the menu entry doesn't start it"; fail=1; return; }
  sleep 2.5
  xdotool mousemove 700 420; sleep 0.5
  picture "$pictures/$look-2-first-screen.png"
  # the title bar and the taskbar, three times as big
  convert "$pictures/$look-2-first-screen.png" -crop 640x90+0+0 +repage -filter point -resize 300% "$pictures/$look-3-window-and-taskbar-icon.png"
  keys alt+h a
  picture "$pictures/$look-4-about.png"
  keys Return r Return e Return ctrl+s
  picture "$pictures/$look-5-save-as-suggested.png"
  keys Return; sleep 0.5
  picture "$pictures/$look-6-saved.png"
  check "$look: the part is saved" test -s "$HOME/Documents/SolidCraft 98/Part1.sc98"
  keys alt+f x
  check "$look: it ends" no_window

  # the drive with the parts on it isn't there today
  sed -i 's|^folder=.*|folder=/media/usb/Parts|' "$HOME/.config/solidcraft98/settings.ini"
  solidcraft98 > /dev/null 2>&1 &
  until_true 10 find_window; sleep 2.5
  keys ctrl+o
  picture "$pictures/$look-7-error.png"
  keys Return
  picture "$pictures/$look-8-after-the-error.png"
  keys Escape alt+f x
  check "$look: it ends again" no_window
  kill $(jobs -p) 2> /dev/null
}
export -f desktop until_true check find_window no_window keys picture
export pictures fail W
for look in light dark; do
  dbus-run-session -- bash -c "desktop $look; exit \$fail" 2> "/tmp/$look.log" || { fail=1; cat "/tmp/$look.log"; }
done
kill $xvfb 2> /dev/null
for look in light dark; do
  for n in 1-menu 2-first-screen 3-window-and-taskbar-icon 4-about 5-save-as-suggested 6-saved 7-error 8-after-the-error; do
    f="$pictures/$look-$n.png"
    [ -s "$f" ] && [ "$(identify -format %k "$f")" -gt 16 ] || { echo "FAILED: no picture $f"; fail=1; }
  done
done
exit $fail
