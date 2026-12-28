#!/bin/sh
# Runs every test file at once, each in its own Neovim with a hard 20 second limit.
cd "$(dirname "$0")/.." || exit 1
out=$(mktemp -d)
for f in ${*:-tests/test_*.lua}; do
  n=$(basename "$f" .lua)
  ( perl -e 'alarm 20; exec @ARGV' "${NVIM_BIN:-nvim}" --clean --headless -n -i NONE -l "$f" >"$out/$n" 2>&1 </dev/null
    echo $? >"$out/$n.code" ) &
done
wait
status=0
for c in "$out"/*.code; do
  n=$(basename "$c" .code); code=$(cat "$c")
  echo "== $n (exit $code)"; cat "$out/$n"
  [ "$code" = 0 ] || status=1
done
rm -r "$out"
exit $status
