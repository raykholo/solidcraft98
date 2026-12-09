#!/bin/sh
# SolidCraft 98 in a terminal: install, for Linux and macOS.
#
#   curl -fsSL https://raykholo.github.io/solidcraft98/install.sh | sh
#   curl -fsSL https://raykholo.github.io/solidcraft98/install.sh | sh -s -- --uninstall
#
# Downloads the newest release's terminal edition for this computer, checks it
# against the release's SHA-256 sums, and puts it in ~/.local/share/solidcraft98
# with a link at ~/.local/bin/sc98. No sudo. Nothing else is touched.
#
# Settings, for the curious:
#   SC98_VERSION=1.3.1   a particular release instead of the newest
#   SC98_HOME, SC98_BIN  where it goes (default above)
#   SC98_ASSETS=<dir>    use downloads already in <dir> instead of fetching them
set -eu

REPO=raykholo/solidcraft98
HOME_DIR=${SC98_HOME:-$HOME/.local/share/solidcraft98}
BIN_DIR=${SC98_BIN:-$HOME/.local/bin}

say() { printf '%s\n' "$*"; }
die() { printf 'SolidCraft 98 setup: %s\n' "$*" >&2; exit 1; }

if [ "${1:-}" = "--uninstall" ]; then
    rm -rf "$HOME_DIR"
    if [ -L "$BIN_DIR/sc98" ]; then rm -f "$BIN_DIR/sc98"; fi
    say "SolidCraft 98 has been removed. Your parts (.sc98 files) were not touched."
    exit 0
fi

# ---- which computer is this? ----
case "$(uname -s)" in
    Linux) os=Linux ;;
    Darwin) os=macOS ;;
    *) die "this installer is for Linux and macOS. On Windows, in PowerShell: irm https://raykholo.github.io/solidcraft98/install.ps1 | iex" ;;
esac
case "${SC98_ARCH:-$(uname -m)}" in
    x86_64 | amd64) arch=x86_64 ;;
    aarch64 | arm64) arch=arm64 ;;
    armv6l | armv7l | armv8l | armhf) arch=armhf ;;   # 32-bit Raspberry Pi OS and other armhf systems
    *) die "there's no SolidCraft 98 terminal edition for $(uname -m) yet (only x86_64, arm64 and 32-bit Arm)." ;;
esac
# a Terminal running under Rosetta says x86_64 on an Apple silicon Mac: use the native one
if [ "$os" = macOS ] && [ -z "${SC98_ARCH:-}" ] && [ "$(sysctl -n sysctl.proc_translated 2>/dev/null || echo 0)" = 1 ]; then
    arch=arm64
fi

# ---- tools ----
if command -v curl > /dev/null 2>&1; then
    fetch() { curl -fsSL -o "$2" "$1"; }
    final_url() { curl -fsSLI -o /dev/null -w '%{url_effective}' "$1"; }
elif command -v wget > /dev/null 2>&1; then
    fetch() { wget -q -O "$2" "$1"; }
    final_url() { wget -S --spider "$1" 2>&1 | sed -n 's/^ *[Ll]ocation: *//p' | tail -n 1 | tr -d '\r'; }
else
    die "it needs curl or wget to download."
fi
if command -v sha256sum > /dev/null 2>&1; then
    sha256() { sha256sum "$1" | cut -d ' ' -f 1; }
elif command -v shasum > /dev/null 2>&1; then
    sha256() { shasum -a 256 "$1" | cut -d ' ' -f 1; }
else
    die "it needs sha256sum or shasum to check the download."
fi
command -v tar > /dev/null 2>&1 || die "it needs tar to unpack the download."

# ---- which release ----
if [ -n "${SC98_VERSION:-}" ]; then
    version=${SC98_VERSION#v}
elif [ -n "${SC98_ASSETS:-}" ]; then
    version=$(ls "$SC98_ASSETS" | sed -n 's/^SolidCraft98-Terminal-\(.*\)-'"$os"'-'"$arch"'\.tar\.gz$/\1/p' | head -n 1)
    [ -n "$version" ] || die "no $os $arch download in $SC98_ASSETS."
else
    tag=$(final_url "https://github.com/$REPO/releases/latest" | sed -n 's|.*/releases/tag/||p')
    [ -n "$tag" ] || die "couldn't find the newest release on github.com/$REPO."
    version=${tag#v}
fi
asset="SolidCraft98-Terminal-$version-$os-$arch.tar.gz"
base="https://github.com/$REPO/releases/download/v$version"

tmp=$(mktemp -d 2> /dev/null || mktemp -d -t sc98)
trap 'rm -rf "$tmp"' EXIT INT TERM

say "SolidCraft 98 $version for $os ($arch)"
if [ -n "${SC98_ASSETS:-}" ]; then
    cp "$SC98_ASSETS/$asset" "$SC98_ASSETS/SHA256SUMS-terminal.txt" "$tmp/" 2> /dev/null ||
        die "$asset or SHA256SUMS-terminal.txt isn't in $SC98_ASSETS."
else
    say "Downloading $asset..."
    fetch "$base/$asset" "$tmp/$asset" || die "there's no $asset in release $version."
    fetch "$base/SHA256SUMS-terminal.txt" "$tmp/SHA256SUMS-terminal.txt" || die "release $version has no SHA256SUMS-terminal.txt."
fi

want=$(awk -v f="$asset" '$2 == f || $2 == "*" f { print $1 }' "$tmp/SHA256SUMS-terminal.txt")
got=$(sha256 "$tmp/$asset")
[ -n "$want" ] || die "$asset isn't listed in SHA256SUMS-terminal.txt."
[ "$want" = "$got" ] || die "the download doesn't match its SHA-256 sum. Nothing was installed. Try again later."
say "Checked: SHA-256 matches."

mkdir -p "$tmp/x"
tar -xzf "$tmp/$asset" -C "$tmp/x"
src="$tmp/x/SolidCraft98-Terminal-$version-$os-$arch"
[ -x "$src/sc98" ] || die "the download doesn't have sc98 in it."
"$src/sc98" --help > /dev/null 2>&1 || die "sc98 won't start on this computer."

mkdir -p "$(dirname "$HOME_DIR")" "$BIN_DIR"
rm -rf "$HOME_DIR"
mv "$src" "$HOME_DIR"
ln -sf "$HOME_DIR/sc98" "$BIN_DIR/sc98"

say ""
say "Installed in $HOME_DIR"
say ""
case ":$PATH:" in
    *":$BIN_DIR:"*) run=sc98 ;;
    *) run="$BIN_DIR/sc98" ;;
esac
say "Run it:            $run"
say "A new part:        $run --new"
say "The keys:          $run --help"
say "A sample:          cd \"$HOME_DIR/Samples\" && $run \"Mounting Plate.sc98\""
say "                   (it opens and saves parts in the folder you start it in)"
[ "$run" = sc98 ] || say "(Add $BIN_DIR to your PATH to type just sc98.)"
say ""
say "Make the window big and the font small: 320 x 120 characters shows every pixel."
say "To remove it:      curl -fsSL https://raykholo.github.io/solidcraft98/install.sh | sh -s -- --uninstall"
