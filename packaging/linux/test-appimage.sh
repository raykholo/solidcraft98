#!/bin/bash
# Starts the AppImage on this system, as a new user would, in a container:
#   test-appimage.sh <AppImage> <version> [picture.png]
set -u
appimage=$(readlink -f "$1") version=$2 picture=${3:-}
. "$(dirname "$0")/test-lib.sh"
export APPIMAGE_EXTRACT_AND_RUN=1          # containers have no FUSE
# before anything is installed: everything it needs is inside
check "starts on the bare system" test "$("$appimage" --version)" = "SolidCraft 98 $version"
[ $fail = 0 ] || exit 1
need_x
export HOME=$(mktemp -d)
"$appimage" > "$HOME/log" 2>&1 & app=$!
focus
[ -z "$picture" ] || picture "$picture"
check "the window has our name" sh -c "xprop -id $W WM_CLASS | grep -q SolidCraft98"
parts="$HOME/Documents/SolidCraft 98"
check "the samples are there, and can be changed" test -w "$parts/Mounting Plate.sc98"
keys r Return e Return ctrl+s Return
check "a part saves with every default" test -s "$parts/Part1.sc98"
keys alt+f x
check "it ends" no_window
kill $app $xvfb 2> /dev/null
[ ! -s "$HOME/log" ] || cat "$HOME/log"
exit $fail
