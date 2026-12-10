#!/bin/bash
# check.sh <version> [dir]: download every file of SolidCraft 98 release v<version>
# (draft or published), check the SHA-256 sums, and start each program the way a
# person would. Prints one PASS/FAIL line per check and exits non-zero on any FAIL.
# Screenshots land in <dir>/shots. Needs gh, podman, 7z, and the images
#   sc-wine (tests/wine), sc98-fb-x86 (freebasic/containers/x86),
#   sc98-lz-x86 (delphi/containers/x86); Arm runs use qemu through podman.
set -u
V=${1:?usage: check.sh <version> [dir]}; V=${V#v}
HERE=$(cd "$(dirname "$0")" && pwd)
D=${2:-$(mktemp -d)}; mkdir -p "$D/shots" "$D/x"; D=$(cd "$D" && pwd)
REPO=${SC98_REPO:-raykholo/solidcraft98}
fails=0
row() { if [ "$2" = PASS ]; then printf 'PASS  %-34s %s\n' "$1" "$3"; else printf 'FAIL  %-34s %s\n' "$1" "$3"; fails=$((fails+1)); fi; }
run() { podman run --rm -v "$D:/d:z" -v "$HERE:/t:ro,z" "$@" 2>&1; }

cd "$D" && rm -f ./*.zip ./*.img ./*.tar.gz ./SHA256SUMS*.txt
gh release download "v$V" --repo "$REPO" -D "$D" >/dev/null || { echo "FAIL  download v$V"; exit 1; }
bad=$(sha256sum -c SHA256SUMS*.txt 2>&1 | grep -v ': OK$' || true)
[ -z "$bad" ] && row "SHA-256 sums" PASS "$(cat SHA256SUMS*.txt | wc -l) files" || row "SHA-256 sums" FAIL "$bad"

# unpack (the Windows program twice: the ZIP and the floppy image)
cd x && rm -rf ./* && unzip -qo "../SolidCraft98-$V.zip" -d zip && 7z x -ofloppy "../SolidCraft98-$V-floppy.img" > /dev/null
for f in ../SolidCraft98-*.tar.gz; do tar xzf "$f"; done
for f in ../SolidCraft98-Delphi-*.zip ../SolidCraft98-Terminal-*-Windows-*.zip; do [ -e "$f" ] && unzip -qo "$f"; done
cd "$D"
win=$(ls -d x/zip/SolidCraft98-*/ | head -1); dw=$(ls -d x/SolidCraft98-Delphi-*/ | head -1)
fb=$(ls -d x/SolidCraft98-Linux-*/ | head -1); tw=$(ls -d x/SolidCraft98-Terminal-*-Windows-*/ | head -1)

o=$(run sc-wine timeout 240 bash /t/wine-start.sh "/d/$win" SolidCraft98.exe zip)
echo "$o" | grep -q "Version $V " && echo "$o" | grep -q "Four View" && row "Windows ZIP (Wine)" PASS "About says $V; Four View opens" || row "Windows ZIP (Wine)" FAIL "$(echo "$o" | tail -2 | tr '\n' ' ')"
o=$(run sc-wine timeout 240 bash /t/wine-start.sh /d/x/floppy SC98.EXE floppy)
echo "$o" | grep -q "Version $V " && echo "$o" | grep -q "Four View" && row "Floppy image (Wine)" PASS "About says $V; Four View opens" || row "Floppy image (Wine)" FAIL "$(echo "$o" | tail -2 | tr '\n' ' ')"
o=$(run sc-wine timeout 120 bash /t/wine-delphi.sh "/d/$dw")
echo "$o" | grep -q "running" && row "Delphi Edition, Windows (Wine)" PASS "window up after 15 s" || row "Delphi Edition, Windows (Wine)" FAIL "$o"
o=$(run sc-wine timeout 120 bash -c "cd '/d/$tw' && WINEDEBUG=-all wine sc98.exe --capture | wc -c")
[ "${o##*$'\n'}" -gt 10000 ] 2>/dev/null && row "Terminal, Windows (Wine)" PASS "first screen ${o##*$'\n'} bytes" || row "Terminal, Windows (Wine)" FAIL "$o"
o=$(run sc98-lz-x86 timeout 60 bash /t/linux-start.sh "/d/$dw" sc98-x86_64 delphi-linux)
echo "$o" | grep -q "running" && row "Delphi Edition, Linux x86_64" PASS "window up after 10 s" || row "Delphi Edition, Linux x86_64" FAIL "$o"
o=$(run sc98-fb-x86 timeout 60 bash /t/linux-start.sh "/d/$fb" sc98-x86_64 fb-linux)
echo "$o" | grep -q "running" && row "FreeBASIC, Linux x86_64" PASS "window up after 10 s" || row "FreeBASIC, Linux x86_64" FAIL "$o"
for t in x/SolidCraft98-Terminal-*-Linux-*/; do
    a=${t%/}; a=${a##*-}
    case $a in x86_64) p=linux/amd64; img=docker.io/library/alpine:latest ;;
               arm64) p=linux/arm64; img=docker.io/library/alpine:latest ;;
               armhf) p=linux/arm/v6; img=docker.io/balenalib/raspberry-pi-debian:bookworm ;;
               *) row "Terminal, Linux $a" FAIL "unknown processor"; continue ;; esac
    o=$(run --platform $p $img sh -c "cd '/d/$t/Samples' && ../sc98 --capture 'Mounting Plate.sc98' | wc -c")
    [ "${o##*$'\n'}" -gt 10000 ] 2>/dev/null && row "Terminal, Linux $a" PASS "sample drawn, ${o##*$'\n'} bytes ($p)" || row "Terminal, Linux $a" FAIL "$(echo "$o" | tail -1)"
done
o=$(run --platform linux/arm/v6 docker.io/balenalib/raspberry-pi-debian:bullseye timeout 1500 bash /t/pi.sh "/d/$fb" "/d/$dw")
echo "$o" | grep -q "shaded render" && row "FreeBASIC, Raspberry Pi (ARMv6)" PASS "$(echo "$o" | grep 'shaded render')" || row "FreeBASIC, Raspberry Pi (ARMv6)" FAIL "$(echo "$o" | tail -2 | tr '\n' ' ')"
echo "$o" | grep -q "Delphi sc98-pi running" && row "Delphi Edition, Raspberry Pi" PASS "window up after 60 s" || row "Delphi Edition, Raspberry Pi" FAIL "$(echo "$o" | tail -2 | tr '\n' ' ')"
echo "(macOS terminal builds: run install-test.yml, mode=draft, on real Macs)"
echo "screenshots: $D/shots"
[ $fails = 0 ]
