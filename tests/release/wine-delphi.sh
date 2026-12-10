#!/bin/bash
# wine-delphi.sh <dir>: starts the Delphi Edition's SolidCraft98.exe under Wine; is it still up after 15 s?
export WINEDEBUG=-all WINEPREFIX=/tmp/wp DISPLAY=:9
Xvfb :9 -screen 0 1024x768x24 >/dev/null 2>&1 & sleep 2; wineboot -i >/dev/null 2>&1
cd "$1" && wine explorer /desktop=sc98,1024x768 SolidCraft98.exe >/dev/null 2>&1 &
sleep 15; pgrep -f SolidCraft98.exe >/dev/null && echo "running after 15 s" || echo "NOT running"
import -window root /d/shots/delphi-windows.png
