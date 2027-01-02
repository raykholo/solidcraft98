#!/bin/bash
# About, updates, the samples, and missing folders, on an account that has
# never seen SolidCraft 98. Headless. Usage: tests/desktop-ui.sh [build/sc98]
# The program runs as it's packed in the .tar.gz, with Samples beside it.
cd "$(dirname "$0")/.."
exe=$(readlink -f "${1:-build/sc98}")
tmp=$(mktemp -d); trap 'chmod -R u+w "$tmp"; rm -rf "$tmp"' EXIT
fail=0
check() { local what=$1; shift; if "$@"; then echo "ok: $what"; else echo "FAILED: $what ($*)"; fail=1; fi; }
mkdir -p tests/out "$tmp/app/Samples" "$tmp/bin"
cp "$exe" "$tmp/app/solidcraft98"
cp ../samples/* "$tmp/app/Samples/"
chmod -R a-w "$tmp/app"                     # as in a package
printf '#!/bin/sh\necho "$1" >> "%s/opened"\n' "$tmp" > "$tmp/bin/xdg-open"; chmod +x "$tmp/bin/xdg-open"
export HOME=$tmp/home PATH=$tmp/bin:$PATH
unset XDG_CONFIG_HOME
set=$HOME/.config/solidcraft98/settings.ini
mkdir -p "$HOME/.config"
ui() { # <number> [file]
  local n=$1; shift
  timeout 60 "$tmp/app/solidcraft98" --headless --log "$tmp/log$n" --script "tests/ui$n.txt" "$@" || { echo "FAILED: ui$n ended with $?"; fail=1; }
}
logged() { grep -qF -- "$2" "$tmp/log$1"; }
want=$(sed -n 's/^#define SC98_VERSION "\(.*\)"/\1/p' src/version.bi)

# an account with no Documents folder, and documents named in German
echo 'XDG_DOCUMENTS_DIR="$HOME/Dokumente"' > "$HOME/.config/user-dirs.dirs"
parts="$HOME/Dokumente/SolidCraft 98"
ui 14
check "the samples are in the documents folder" test -w "$parts/Mounting Plate.sc98"
check "all of them" test "$(ls "$parts" | grep -vc Part)" = "$(ls ../samples | wc -l)"
check "the first screen says so" logged 14 "status: Ready. File, Open has 4 sample parts"
check "Open starts there" logged 14 "file dialog: Open in $parts"
check "a sample opens" logged 14 "status: Opened $parts/Mounting Plate.sc98"
check "and saves in place" logged 14 "status: Saved $parts/Mounting Plate.sc98"
check "a new part saves with every default" test -s "$parts/Part3.sc98"
cp "$parts/Part3.sc98" "$tmp/part3"; echo mine > "$parts/Flange.solidcraft"
ui 14
check "the same again doesn't replace it" cmp -s "$tmp/part3" "$parts/Part3.sc98"
check "but takes the next name" test -s "$parts/Part3 (2).sc98"
check "a folder that exists is left alone" test "$(cat "$parts/Flange.solidcraft")" = mine

ui 13
check "About says the version" logged 13 "about: Version ${VERSION:-$want} |"
check "About says what leaves the computer" logged 13 "Nothing leaves your computer."
check "Check for Updates opens the downloads page, once" test "$(cat "$tmp/opened")" = https://github.com/raykholo/solidcraft98/releases/latest
out=$(printf '%s\n' "menu Help > About" look quit | timeout 20 "$tmp/app/solidcraft98" --remote --headless)
check "About says that remote control is on" grep -qF "Remote control is on" <<< "$out"
check "nothing else opened it" test "$(wc -l < "$tmp/opened")" = 1

sed -i "s|^folder=.*|folder=$tmp/usb/Parts|" "$set"; echo "future=kept" >> "$set"
ui 15
check "the missing folder is named" logged 15 "msgbox: The folder"
check "No opens nothing" test "$(sed '/said no/,$d' "$tmp/log15" | grep -c 'file dialog')" = 0
check "Yes goes to the parts folder" logged 15 "file dialog: Open in $parts"

mkdir -p "$tmp/usb"; cp "$parts/Mounting Plate.sc98" "$tmp/usb/Plate.sc98"
printf '%s\n' "wait 300" > "$tmp/gone.txt"
( sleep 1; rm -rf "$tmp/usb" ) &
sed '0,/wait 200/s//wait 2000/' tests/ui16.txt > "$tmp/ui16.txt"
timeout 60 "$tmp/app/solidcraft98" --headless --log "$tmp/log16" --script "$tmp/ui16.txt" "$tmp/usb/Plate.sc98"; wait
check "saving says that the folder is gone" logged 16 "msgbox: Run-time error '76': Path not found"
check "and saves in the parts folder" test -s "$parts/Plate.sc98"
check "unknown settings are kept" grep -qx "future=kept" "$set"

chmod a-w "$parts"
if [ ! -w "$parts" ]; then                  # not as root, who can write anywhere
  timeout 60 "$tmp/app/solidcraft98" --headless --log "$tmp/log17" --script tests/ui16.txt "$parts/Mounting Plate.sc98"
  check "a file that can't be written is named" logged 17 "msgbox: Run-time error '75': Path/File access error"
  check "and another folder is offered" logged 17 "file dialog: Save As in $HOME"
fi
exit $fail
