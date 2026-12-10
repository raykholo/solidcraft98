#!/bin/bash
# x.sh <dir> <binary> <shot>: starts a Linux build on a virtual screen with the sample, screenshots it after 10 s.
Xvfb :9 -screen 0 1024x768x24 >/dev/null 2>&1 & sleep 2
export DISPLAY=:9
cd "$1"
"./$2" "Samples/Mounting Plate.sc98" > /tmp/out.txt 2>&1 & P=$!
sleep 10
if kill -0 $P 2>/dev/null; then echo "running after 10 s"; else echo "EXITED:"; cat /tmp/out.txt; fi
import -window root "/d/shots/$3.png"
