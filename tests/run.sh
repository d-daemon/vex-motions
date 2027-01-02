#!/bin/sh
# Runs the test files, as many at once as there are cores, each in its own Neovim with a hard 60 second limit.
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
export out
printf '%s\n' ${*:-tests/test_*.lua} | xargs -n 1 -P "$(getconf _NPROCESSORS_ONLN)" sh -c '
  n=$(basename "$1" .lua)
  perl -e "alarm 60; exec @ARGV" "${NVIM_BIN:-nvim}" --clean --headless -n -i NONE -l "$1" >"$out/$n" 2>&1 </dev/null
  echo $? >"$out/$n.code"' sh
status=0
for c in "$out"/*.code; do
  n=$(basename "$c" .code); code=$(cat "$c")
  echo "== $n (exit $code)"; cat "$out/$n"
  [ "$code" = 0 ] || status=1
done
rm -r "$out"
exit $status
