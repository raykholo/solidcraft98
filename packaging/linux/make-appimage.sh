#!/bin/bash
# Packs the program as an AppImage that can be updated in small steps:
#   make-appimage.sh <program> <output folder>
# Writes SolidCraft98-<version>-x86_64.AppImage and its .zsync, which
# AppImageUpdate and the like use to fetch only what changed.
#
# Everything the program needs is inside, except glibc: run this on the oldest
# system it should start on. appimagetool and its runtime come from their own
# releases, pinned by version and SHA-256, into $APPIMAGE_TOOLS.
# Needs curl, file, patchelf, python3, desktop-file-utils, and zsync.
set -euo pipefail
program=$(readlink -f "$1")
mkdir -p "$2"; out=$(cd "$2" && pwd)
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
version=$("$here/version.sh")
name=SolidCraft98-$version-x86_64.AppImage
update="gh-releases-zsync|raykholo|solidcraft98|latest|SolidCraft98-*-x86_64.AppImage.zsync"

TOOL_VERSION=1.9.1
TOOL_SHA256=ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0
RUNTIME_VERSION=20251108
RUNTIME_SHA256=2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d
for need in curl file patchelf python3 zsyncmake desktop-file-validate; do
  command -v $need > /dev/null || { echo "make-appimage.sh: $need is needed" >&2; exit 1; }
done
tools=${APPIMAGE_TOOLS:-$root/freebasic/build/appimage-tools}
mkdir -p "$tools"; tools=$(cd "$tools" && pwd)
fetch() { # <address> <file> <sha256>
  [ -f "$tools/$2" ] || { curl -fsSL --retry 3 -o "$tools/$2.part" "$1"; mv "$tools/$2.part" "$tools/$2"; }
  echo "$3  $tools/$2" | sha256sum --check --strict --quiet -
}
fetch "https://github.com/AppImage/appimagetool/releases/download/$TOOL_VERSION/appimagetool-x86_64.AppImage" "appimagetool-$TOOL_VERSION" "$TOOL_SHA256"
fetch "https://github.com/AppImage/type2-runtime/releases/download/$RUNTIME_VERSION/runtime-x86_64" "runtime-$RUNTIME_VERSION" "$RUNTIME_SHA256"
chmod +x "$tools/appimagetool-$TOOL_VERSION"

work=$(mktemp -d); trap 'rm -rf "${work:?}"' EXIT
app=$work/SolidCraft98.AppDir
"$here/install-tree.sh" "$program" "$app/usr"

# the libraries, all but glibc's own, each with its package's license
lib=$app/usr/lib/solidcraft98 licenses=$app/usr/share/licenses/solidcraft98
mkdir -p "$lib" "$licenses/libraries"
cp "$root/LICENSE" "$root/NOTICE" "$licenses/"
ldd "$program" | awk '$3 ~ /^\// {print $3}' > "$work/libraries"
while read -r so; do
  # a library can be listed under /lib and packaged under /usr/lib
  package=$(dpkg -S "$(readlink -f "$so")" 2> /dev/null || dpkg -S "$(readlink -f "$so" | sed 's|^/usr||')")
  package=${package%%:*}
  if [ "$package" = libc6 ]; then continue; fi
  install -m644 "$so" "$lib/$(basename "$so")"
  cp "/usr/share/doc/$package/copyright" "$licenses/libraries/$package.txt"
done < "$work/libraries"
for so in "$lib"/*; do patchelf --force-rpath --set-rpath '$ORIGIN' "$so"; done
patchelf --force-rpath --set-rpath '$ORIGIN/../lib/solidcraft98' "$app/usr/bin/solidcraft98"
for so in libX11.so.6 libXpm.so.4 libXrandr.so.2; do
  [ -f "$lib/$so" ] || { echo "make-appimage.sh: $so is missing" >&2; exit 1; }
done
[ ! -e "$lib/libc.so.6" ] || { echo "make-appimage.sh: glibc doesn't belong in there" >&2; exit 1; }

desktop-file-validate "$here/solidcraft98.desktop"
ln -s usr/bin/solidcraft98 "$app/AppRun"
ln -s usr/share/applications/solidcraft98.desktop "$app/solidcraft98.desktop"
cp "$app/usr/share/icons/hicolor/256x256/apps/solidcraft98.png" "$app/solidcraft98.png"
ln -s solidcraft98.png "$app/.DirIcon"

(cd "$work" && ARCH=x86_64 VERSION=$version APPIMAGE_EXTRACT_AND_RUN=1 "$tools/appimagetool-$TOOL_VERSION" --no-appstream \
  --runtime-file "$tools/runtime-$RUNTIME_VERSION" -u "$update" "$app" "$name")
[ -s "$work/$name.zsync" ] || { echo "make-appimage.sh: no .zsync file was written" >&2; exit 1; }
[ "$("$work/$name" --appimage-updateinformation)" = "$update" ] || { echo "make-appimage.sh: the update data is wrong" >&2; exit 1; }
[ "$(APPIMAGE_EXTRACT_AND_RUN=1 "$work/$name" --version)" = "SolidCraft 98 $version" ] || { echo "make-appimage.sh: it doesn't start as version $version" >&2; exit 1; }
mv -f "$work/$name" "$work/$name.zsync" "$out/"
ls -la "$out/$name" "$out/$name.zsync"
