#!/bin/bash
# Runs every UI script headless, at the same time, and checks that each one
# ends well and takes all its pictures. Usage: tests/all-ui.sh [build/sc98]
cd "$(dirname "$0")/.."
exe=$(readlink -f "${1:-build/sc98}")
tmp=$(mktemp -d); trap 'rm -rf "${tmp:?}"' EXIT
mkdir -p tests/out
run() { # <number> [options or file]
  local n=$1 shot; shift
  # a home and an output folder of its own: some scripts use the same names
  mkdir -p "$tmp/$n/home/Documents" "$tmp/$n/tests/out"
  cp tests/*.solidcraft tests/*.sc98 "$tmp/$n/home/Documents/"; cp tests/*.solidcraft tests/*.sc98 "tests/ui$n.txt" "$tmp/$n/tests/"
  (cd "$tmp/$n" && env -u XDG_CONFIG_HOME HOME="$tmp/$n/home" timeout 110 "$exe" --headless --log tests/out/log.txt --script "tests/ui$n.txt" "$@") \
    || { echo "FAILED: ui$n ended with $?"; return 1; }
  for shot in $(awk '$1 == "shot" {print $2}' "tests/ui$n.txt"); do
    [ -s "$tmp/$n/$shot" ] || { echo "FAILED: ui$n took no picture $shot"; return 1; }
    cp "$tmp/$n/$shot" "tests/out/ui$n-$(basename "$shot")"
  done
  cp "$tmp/$n/tests/out/log.txt" "tests/out/ui$n.log"
  echo "ok: ui$n"
}
pids=()
for n in 1 2 3 4 5 8 10 11 12; do run $n & pids+=($!); done
run 6 tests/Flange.solidcraft & pids+=($!)
run 7 "tests/Mounting Plate.sc98" & pids+=($!)
run 9 --y2ktest & pids+=($!)
fail=0
for p in "${pids[@]}"; do wait "$p" || fail=1; done
exit $fail
