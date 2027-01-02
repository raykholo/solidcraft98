#!/bin/bash
# Installs the .deb the ways people will, in a container:
#   test-deb.sh <new .deb> <older .deb> <.tar.gz> <version>
# First the .tar.gz is used, then the older .deb, then the new one over it,
# and then it's removed. Settings and parts have to survive all of that.
set -u
new=$(readlink -f "$1") old=$(readlink -f "$2") tar=$(readlink -f "$3") version=$4
. "$(dirname "$0")/test-lib.sh"
need_x ca-certificates desktop-file-utils shared-mime-info libglib2.0-bin hicolor-icon-theme
export HOME=$(mktemp -d)
parts="$HOME/Documents/SolidCraft 98" set="$HOME/.config/solidcraft98/settings.ini"
saved() { grep -qx "$1" "$set" 2> /dev/null; }
size_is() { [ "$(xwininfo -id "$W" | awk '/Width:|Height:/ {printf "%s ", $2}')" = "$1 $2 " ]; }
program_version() { "$1" --version; }
quit() { keys alt+f x; check "it ends" no_window; }
install_deb() { apt-get install -y -qq --no-install-recommends "$1" > "$HOME/apt" 2>&1 || { cat "$HOME/apt"; echo "FAILED: apt can't install $1"; exit 1; }; }

mkdir "$HOME/unpacked"; tar -xzf "$tar" -C "$HOME/unpacked" --strip-components=1
apt-get install -y -qq --no-install-recommends libx11-6 libxext6 libxpm4 libxrandr2 > /dev/null   # as its README says
"$HOME/unpacked/sc98-x86_64" > /dev/null 2>&1 &
focus
xdotool windowsize "$W" 900 640
check "the .tar.gz remembers the window" saved window.width=900
keys r Return e Return ctrl+s Return
check "and saves a part" test -s "$parts/Part1.sc98"
quit
before=$(cat "$set") part=$(md5sum < "$parts/Part1.sc98")

install_deb "$old"
check "the older .deb is installed" test "$(program_version solidcraft98)" = "SolidCraft 98 $(dpkg-deb -f "$old" Version)"
solidcraft98 > /dev/null 2>&1 &
focus
check "it has the .tar.gz's window size" size_is 900 640
xdotool windowsize "$W" 940 660; check "and remembers a new one" saved window.width=940
quit
before_new=$(cat "$set")

install_deb "$new"
check "the new .deb is installed over it" test "$(program_version solidcraft98)" = "SolidCraft 98 $version"
check "installing leaves the settings alone" test "$(cat "$set")" = "$before_new"
solidcraft98 > /dev/null 2>&1 &
focus
check "it has the older one's window size" size_is 940 660
quit
check "the folder from before is still set" saved "folder=$parts"
check "the menu knows it" test -s /usr/share/applications/solidcraft98.desktop
check "a .sc98 file has our type" sh -c "gio info -a standard::content-type '$parts/Part1.sc98' | grep -q application/x-solidcraft98-part"
check "and opens with it" grep -q "^application/x-solidcraft98-part=solidcraft98.desktop" /usr/share/applications/mimeinfo.cache
for size in 16 24 32 48 64 96 128 256; do
  check "icon, $size pixels" test "$(identify -format '%wx%h' /usr/share/icons/hicolor/${size}x${size}/apps/solidcraft98.png)" = "${size}x${size}"
done
cp "/usr/share/solidcraft98/samples/Mounting Plate.sc98" "$HOME/plate.sc98"

apt-get purge -y -qq solidcraft98 > /dev/null
check "removing it removes the program" test ! -e /usr/bin/solidcraft98
check "and everything of its own" test -z "$(find /usr/share -iname '*solidcraft98*')"
check "the part is still there" test "$(md5sum < "$parts/Part1.sc98")" = "$part"
check "the samples too" test -s "$parts/Mounting Plate.sc98"
check "and the settings" saved "folder=$parts"
[ -n "$before" ] || fail=1
kill $xvfb 2> /dev/null
exit $fail
