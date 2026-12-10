#!/bin/bash
# pi.sh <freebasic dir> <delphi dir>: on (emulated) Raspberry Pi OS, time the FreeBASIC
# edition's headless render and check the Delphi Edition's window stays up.
set -e
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null && apt-get install -y -qq libx11-6 libxext6 libxpm4 libxrandr2 libgtk2.0-0 xvfb imagemagick procps >/dev/null 2>&1
cd "$1" && timeout 300 ./sc98-pi --headless --bench "Samples/Mounting Plate.sc98" | tail -3
Xvfb :9 -screen 0 1024x768x24 >/dev/null 2>&1 & sleep 3; export DISPLAY=:9
set +e
cd "$2" && ./sc98-pi "Samples/Mounting Plate.sc98" > /tmp/o.txt 2>&1 & P=$!
sleep 60
if kill -0 $P 2>/dev/null; then echo "Delphi sc98-pi running after 60 s"; else echo "Delphi sc98-pi EXITED"; cat /tmp/o.txt; fi
import -window root /d/shots/delphi-pi.png
