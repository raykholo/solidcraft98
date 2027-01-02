#!/bin/bash
# Lays the program out under a folder, as both packages have it:
#   install-tree.sh <program> <folder>      e.g. build/sc98 pkg/usr
# A missing picture, sample, or text stops it.
set -euo pipefail
program=$1 to=$2
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
install -Dm755 "$program" "$to/bin/solidcraft98"
install -Dm644 "$here/solidcraft98.desktop" "$to/share/applications/solidcraft98.desktop"
install -Dm644 "$here/solidcraft98-mime.xml" "$to/share/mime/packages/solidcraft98.xml"
install -Dm644 "$here/io.github.raykholo.solidcraft98.metainfo.xml" "$to/share/metainfo/io.github.raykholo.solidcraft98.metainfo.xml"
install -d "$to/share/solidcraft98/samples"
install -m644 "$root"/samples/*.sc98 "$root"/samples/*.solidcraft "$to/share/solidcraft98/samples/"
python3 "$here/make-icons.py" "$to/share/icons"
find "$to" -type d -exec chmod 755 {} +
find "$to/share/icons" -type f -exec chmod 644 {} +
