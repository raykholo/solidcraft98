#!/bin/bash
# Packs the program as a .deb:
#   make-deb.sh <program> <amd64|armhf> <output folder>
# Run it on the system the program was built on: dpkg-shlibdeps reads which
# libraries the program needs, and from which version, out of the program and
# that system's packages. Needs dpkg-dev and python3.
set -euo pipefail
program=$(readlink -f "$1") arch=$2
mkdir -p "$3"; out=$(cd "$3" && pwd)
here=$(cd "$(dirname "$0")" && pwd); root=$(cd "$here/../.." && pwd)
version=$("$here/version.sh")
[ "$(dpkg --print-architecture)" = "$arch" ] || { echo "make-deb.sh: this system is $(dpkg --print-architecture), not $arch" >&2; exit 1; }
[ "$("$program" --version)" = "SolidCraft 98 $version" ] || { echo "make-deb.sh: the program isn't version $version" >&2; exit 1; }

work=$(mktemp -d); trap 'rm -rf "${work:?}"' EXIT
pkg=$work/pkg
mkdir -p "$pkg/DEBIAN" "$work/debian"
"$here/install-tree.sh" "$program" "$pkg/usr"
doc=$pkg/usr/share/doc/solidcraft98
mkdir -p "$doc"
install -m644 "$root/NOTICE" "$doc/NOTICE"
{
  echo "Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/"
  echo "Upstream-Name: SolidCraft 98"
  echo "Source: https://github.com/raykholo/solidcraft98"
  echo "Comment:"
  sed 's/^$/./; s/^/ /' "$root/NOTICE"
  echo
  echo "Files: *"
  echo "Copyright: 2026 SolidCraft 98 contributors"
  echo "License: Expat"
  sed -n '5,$p' "$root/LICENSE" | sed 's/^$/./; s/^/ /'
} > "$doc/copyright"
chmod 644 "$doc/copyright"
{
  echo "solidcraft98 ($version) stable; urgency=low"
  echo
  echo "  * What's new: https://github.com/raykholo/solidcraft98/releases"
  echo
  echo " -- SolidCraft 98 contributors <raykholo@users.noreply.github.com>  $(LC_ALL=C date -R)"
} | gzip -9n > "$doc/changelog.gz"
chmod 644 "$doc/changelog.gz"

# what it needs, read from the program
printf 'Source: solidcraft98\n\nPackage: solidcraft98\nArchitecture: any\n' > "$work/debian/control"
depends=$(cd "$work" && dpkg-shlibdeps -O "$pkg/usr/bin/solidcraft98" | sed -n 's/^shlibs:Depends=//p')
[ -n "$depends" ] || { echo "make-deb.sh: dpkg-shlibdeps found no dependencies" >&2; exit 1; }

cat > "$pkg/DEBIAN/control" <<END
Package: solidcraft98
Version: $version
Architecture: $arch
Maintainer: SolidCraft 98 contributors <raykholo@users.noreply.github.com>
Installed-Size: $(du -sk --apparent-size "$pkg/usr" | cut -f1)
Depends: $depends
Recommends: xdg-utils
Section: graphics
Priority: optional
Homepage: https://github.com/raykholo/solidcraft98
Description: CAD program in the style of 1998
 Sketch a rectangle or a circle, extrude or revolve it, drill holes, and
 export the part for a 3D printer. Sample parts come with it.
 .
 It is a parody. It is not affiliated with SolidCraft, and not endorsed by it.
END
(cd "$pkg" && find usr -type f -print0 | LC_ALL=C sort -z | xargs -0 md5sum) > "$pkg/DEBIAN/md5sums"
find "$pkg" -type d -exec chmod 755 {} +
chmod 644 "$pkg"/DEBIAN/*
# xz, because Debian 11 and Raspberry Pi OS of that age can't read zstd
deb=$out/solidcraft98_${version}_${arch}.deb
dpkg-deb --root-owner-group -Zxz --build "$pkg" "$deb"
dpkg-deb --info "$deb" | grep -E "^ (Version|Depends|Installed-Size)"
