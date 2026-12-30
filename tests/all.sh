#!/bin/bash
# Every check there is, the parts of the main suite side by side.
#   tests/all.sh            uses lua5.4; LUA=/path/to/lua to use another
set -u
cd "$(dirname "$0")/.."
LUA="${LUA:-lua5.4}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

names=() pids=()
start() { local n="$1"; shift; "$LUA" "$@" > "$OUT/$n" 2>&1 & names+=("$n"); pids+=($!); }
for part in rest search compare saved 760x680 470x380 1400x900; do start "$part" tests/run.lua "$part"; done
start look tests/test_look.lua

bad=0
for i in "${!pids[@]}"; do
  if wait "${pids[$i]}"; then
    echo "ok    ${names[$i]}: $(tail -n 1 "$OUT/${names[$i]}")"
  else
    bad=1
    echo "FAIL  ${names[$i]}"
    cat "$OUT/${names[$i]}"
  fi
done
exit $bad
