#!/usr/bin/env bash
# Offline self-test of update-formula.py. Prints "PASS n/n" or exits 1.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$HERE/../Formula/kstep.rb"
CASK_SRC="$HERE/../Casks/kstep-desktop.rb"
YML="$HERE/../.github/workflows/update-formula.yml"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
TOTAL=0; PASSED=0
check() { TOTAL=$((TOTAL + 1)); if [ "$2" -eq 0 ]; then PASSED=$((PASSED + 1)); else echo "FAIL: $1" >&2; fi; }
C=$(printf 'c%.0s' $(seq 64)); A=$(printf 'a%.0s' $(seq 64)); B=$(printf 'b%.0s' $(seq 64))
run() { python3 -I "$HERE/update-formula.py" "$@" --formula "$WORK/f.rb" --cask "$WORK/c.rb" >"$WORK/out" 2>"$WORK/err"; }
fresh() { cp "$SRC" "$WORK/f.rb"; cp "$CASK_SRC" "$WORK/c.rb"; }
snap() { cp "$WORK/f.rb" "$WORK/f.snap"; cp "$WORK/c.rb" "$WORK/c.snap"; }
unchanged_both() { cmp -s "$WORK/f.rb" "$WORK/f.snap" && cmp -s "$WORK/c.rb" "$WORK/c.snap"; }
want() { run "${@:2}"; local rc=$?; [ "$rc" -eq "$1" ]; check "rc=$rc want $1: ${*:2}" $?; }

fresh; want 0 1.2.3 "$A" "$B"
cmp -s "$WORK/c.rb" "$CASK_SRC"; check "no desktop entry leaves the cask untouched" $?
grep -q "cask skipped" "$WORK/out"; check "reports cask skipped" $?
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
echo "--- desktop"
DURL="https://github.com/kstep-lang/kSTEP/releases/download/v1.2.3/kSTEP-1.2.3.dmg"
fresh; want 0 1.2.3 "$A" "$B" --desktop-sha256 "$C"
grep -q '^  version "1.2.3"$' "$WORK/c.rb" && grep -q "^  sha256 \"$C\"$" "$WORK/c.rb"; check "cask version and sha rewritten" $?
! grep -q '^  disable! ' "$WORK/c.rb"; check "disable! removed" $?
grep -qF '  url "https://github.com/kstep-lang/kSTEP/releases/download/v#{version}/kSTEP-#{version}.dmg"' "$WORK/c.rb"; check "cask url line unchanged" $?
ruby -c "$WORK/c.rb" >/dev/null 2>&1; check "cask is valid ruby" $?
grep -q 'download/v1.2.3/kstep-1.2.3-macos' "$WORK/f.rb"; check "formula also at 1.2.3" $?
! awk 'p==""&&$0==""{f=1} {p=$0} END{exit !f}' "$WORK/c.rb"; check "no double blank line after disable! removal" $?
grep -q 'cask updated to 1.2.3' "$WORK/out"; check "reports cask updated" $?
snap; want 0 1.2.3 "$A" "$B" --desktop-sha256 "$C"
unchanged_both; check "desktop idempotent" $?
grep -q 'cask unchanged' "$WORK/out"; check "reports cask unchanged" $?
want 0 1.2.3 "$A" "$B" --desktop-sha256 "$C" --desktop-url "$DURL"
# downgrade is all-or-nothing
fresh; sed -i.bak 's/^  version "0.0.0"/  version "2.0.0"/' "$WORK/c.rb"; snap
want 1 1.3.0 "$A" "$B" --desktop-sha256 "$C"
unchanged_both; check "cask downgrade leaves formula untouched too" $?
want 0 1.3.0 "$A" "$B" --desktop-sha256 "$C" --allow-downgrade
fresh; want 0 0.0.0 "$A" "$B" --allow-downgrade
want 0 0.0.1 "$A" "$B" --desktop-sha256 "$C"
# hostile desktop input
hostile() { fresh; snap; want 1 "$@"; unchanged_both; check "untouched after: ${*:2:3} ${*:5}" $?; }
hostile 1.2.3 "$A" "$B" --desktop-sha256 "${C:0:63}"
hostile 1.2.3 "$A" "$B" --desktop-sha256 "$(printf %s "$C" | tr a-f A-F)"
hostile 1.2.3 "$A" "$B" --desktop-sha256 "$C;"
hostile 1.2.3 "$A" "$B" --desktop-sha256 "$C"$'\nx'
hostile 1.2.3 "$A" "$B" --desktop-sha256 '"; system "x'
hostile 1.2.3 "$A" "$B" --desktop-sha256 "$C" --desktop-url "https://evil.example/kSTEP-1.2.3.dmg"
hostile 1.2.3 "$A" "$B" --desktop-sha256 "$C" --desktop-url "https://github.com/other/repo/releases/download/v1.2.3/kSTEP-1.2.3.dmg"
hostile 1.2.3 "$A" "$B" --desktop-sha256 "$C" --desktop-url "https://github.com/kstep-lang/kSTEP/releases/download/1.2.3/kSTEP-1.2.3.dmg"
hostile 1.2.3 "$A" "$B" --desktop-sha256 "$C" --desktop-url "https://github.com/kstep-lang/kSTEP/releases/download/v1.2.4/kSTEP-1.2.4.dmg"
hostile 1.2.3 "$A" "$B" --desktop-url "$DURL"
hostile '1.2.3"; system "x' "$A" "$B" --desktop-sha256 "$C"
# unexpected cask layouts
badcask() { fresh; "$@"; snap; want 1 1.2.3 "$A" "$B" --desktop-sha256 "$C"; unchanged_both; check "bad cask layout rejected and untouched" $?; }
badcask perl -i -pe 's/^(  version "0.0.0")$/$1\n  version "0.0.1"/' "$WORK/c.rb"
badcask sed -i.bak '/^  sha256/d' "$WORK/c.rb"
badcask sed -i.bak 's#github.com/kstep-lang#evil.example/kstep-lang#' "$WORK/c.rb"
badcask sed -i.bak 's/^  version "0.0.0"/  version "latest"/' "$WORK/c.rb"
badcask perl -i -pe 's/^(  disable! .*)$/$1\n$1/' "$WORK/c.rb"
fresh; rm "$WORK/c.rb"; want 1 1.2.3 "$A" "$B" --desktop-sha256 "$C"
cmp -s "$WORK/f.rb" "$SRC"; check "missing cask leaves formula untouched" $?
# invariants on repo files
ruby -c "$CASK_SRC" >/dev/null 2>&1; check "repo cask is valid ruby" $?
if grep -q '^  version "0.0.0"' "$CASK_SRC"; then grep -q '^  disable! ' "$CASK_SRC"; check "placeholder cask is disabled" $?; fi
grep -q 'git add Formula/kstep.rb Casks/kstep-desktop.rb' "$YML"; check "workflow adds formula and cask together" $?
! awk '/^ *run: \|/{r=1;next} /^      - name:/{r=0} r && /\$\{\{/{print}' "$YML" | grep -q .; check "no expression in run blocks" $?
lim=$(grep -o 'max-filesize [0-9]*' "$YML" | awk '{print $2}' | sort -n | tail -1); [ "${lim:-0}" -ge 300000000 ]; check "dmg size limit >= 300 MB" $?
echo "PASS $PASSED/$TOTAL"
[ "$PASSED" -eq "$TOTAL" ]
