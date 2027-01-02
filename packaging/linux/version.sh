#!/bin/bash
# Prints the version to build. VERSION says which, as 1.4.0 or as the tag
# v1.4.0; otherwise it's the one in freebasic/src/version.bi.
set -euo pipefail
v=${VERSION:-}
[ -n "$v" ] || v=$(sed -n 's/^#define SC98_VERSION "\(.*\)"/\1/p' "$(dirname "$0")/../../freebasic/src/version.bi")
v=${v#v}
[[ $v =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || { echo "version.sh: \"$v\" isn't a version such as 1.4.0" >&2; exit 1; }
echo "$v"
