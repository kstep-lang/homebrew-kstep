#!/usr/bin/env bash
# Offline self-test of update-formula.py. Prints "PASS n/n" or exits 1.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$HERE/../Formula/kstep.rb"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
TOTAL=0; PASSED=0
check() { TOTAL=$((TOTAL + 1)); if [ "$2" -eq 0 ]; then PASSED=$((PASSED + 1)); else echo "FAIL: $1" >&2; fi; }
A=$(printf 'a%.0s' $(seq 64)); B=$(printf 'b%.0s' $(seq 64))
run() { python3 -I "$HERE/update-formula.py" "$@" --formula "$WORK/f.rb" >"$WORK/out" 2>"$WORK/err"; }
fresh() { cp "$SRC" "$WORK/f.rb"; }
want() { run "${@:2}"; local rc=$?; [ "$rc" -eq "$1" ]; check "rc=$rc want $1: ${*:2}" $?; }

fresh; want 0 1.2.3 "$A" "$B"
grep -q 'v1.2.3/kstep-1.2.3-linux-x86-64-native.zip"' "$WORK/f.rb"; check "linux url carries the version" $?
grep -q "download/v1.2.3/kstep-1.2.3-macos-aarch64-native.zip\"" "$WORK/f.rb"; check "macos url rewritten" $?
grep -q "sha256 \"$A\"" "$WORK/f.rb" && grep -q "sha256 \"$B\"" "$WORK/f.rb"; check "both shas rewritten" $?
ruby -c "$WORK/f.rb" >/dev/null 2>&1; check "result is valid ruby" $?
cp "$WORK/f.rb" "$WORK/after1"; want 0 1.2.3 "$A" "$B"
cmp -s "$WORK/f.rb" "$WORK/after1"; check "idempotent" $?
grep -q unchanged "$WORK/out"; check "reports unchanged" $?
want 1 1.2.2 "$A" "$B"
grep -q downgrade "$WORK/err"; check "downgrade refused" $?
want 0 1.2.2 "$A" "$B" --allow-downgrade
want 0 1.3.0 "$A" "$B" --macos-url "https://github.com/kstep-lang/kSTEP/releases/download/v1.3.0/kstep-1.3.0-macos-aarch64-native.zip"
fresh
want 1 1.2.3 "${A:0:63}" "$B"
want 1 1.2.3 "$A" "$(printf %s "$B" | tr a-f A-F)"
want 1 1.2.3 "$A" "$B;"
want 1 '1.2.3"; system "x' "$A" "$B"
want 1 '1.2.3' "$A" "$B" --linux-url "https://evil.example/kstep-1.2.3-linux-x86-64-native.zip"
want 1 '1.2.3' "$A" "$B" --macos-url "https://github.com/other/repo/releases/download/v1.2.3/kstep-1.2.3-macos-aarch64-native.zip"
want 1 '01.2.3' "$A" "$B"
want 1 '1.2.3-rc1' "$A" "$B"
cmp -s "$WORK/f.rb" "$SRC"; check "rejected input leaves the formula untouched" $?
sed -i.bak 's/macos-aarch64-native.zip"/macos-native.zip"/' "$WORK/f.rb"; want 1 1.2.3 "$A" "$B"
echo "PASS $PASSED/$TOTAL"
[ "$PASSED" -eq "$TOTAL" ]
