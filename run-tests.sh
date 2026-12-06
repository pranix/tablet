#!/usr/bin/env bash
# Runs the tablet checks: capability audit, crush-test suite, CLI fixture
# tests, crush-pkg check. Expects a crush 0.13.0 toolchain (or set
# CRUSH_BIN), a text-crush checkout (or set TEXT_SRC), and a crush-test
# checkout (or set CRUSH_TEST_SRC).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
CRUSH_BIN="${CRUSH_BIN:-$HOME/workspace/crush-bin/crush-0.13.0-x86_64-unknown-linux-gnu}"
CRUSH_RUN="${CRUSH_RUN:-$CRUSH_BIN/crush-run}"
CRUSH_PKG="${CRUSH_PKG:-$CRUSH_BIN/crush-pkg}"
TEXT_SRC="${TEXT_SRC:-$HOME/workspace/text-crush/src}"
CRUSH_TEST_SRC="${CRUSH_TEST_SRC:-$HOME/workspace/crush-test/src}"

fail() { echo "FAIL: $*" >&2; exit 1; }

run_tablet() {
    "$CRUSH_RUN" run -L "$TEXT_SRC" --fs --fs-root "$ROOT" --max-steps 50000000 "$ROOT/src/tablet.crush" -- "$@" < /dev/null
}

check_table() {
    local fixture="$1" expected="$2"
    run_tablet "$fixture" > /tmp/tablet-out.txt
    if ! diff -u "$ROOT/$expected" /tmp/tablet-out.txt > /tmp/tablet-diff.txt; then
        echo "--- diff ($fixture vs $expected):" >&2
        cat /tmp/tablet-diff.txt >&2
        fail "table output for $fixture differs from $expected"
    fi
    echo "OK: $fixture"
}

echo "=== 1. Capability audit on src/tablet.crush ==="
CAPS_OUT="$("$CRUSH_RUN" caps -L "$TEXT_SRC" "$ROOT/src/tablet.crush")"
echo "$CAPS_OUT"
echo "$CAPS_OUT" | grep -qF -- "--fs: fs.exists, fs.read" \
    || fail "caps must list exactly fs.exists, fs.read"
echo "$CAPS_OUT" | grep -qF -- "--polyglot" \
    && fail "caps must not list polyglot"
echo "OK: tablet needs only fs.exists, fs.read"

echo ""
echo "=== 2. Running tests/test_tablet.crush (powered by crush-test) ==="
"$CRUSH_RUN" run -L "$ROOT/src" -L "$TEXT_SRC" -L "$CRUSH_TEST_SRC" --max-steps 50000000 "$ROOT/tests/test_tablet.crush" < /dev/null

echo ""
echo "=== 3. CLI fixture tests ==="
check_table tests/fixtures/simple.csv tests/fixtures/simple.expected
check_table tests/fixtures/ragged.csv tests/fixtures/ragged.expected
check_table tests/fixtures/single-column.csv tests/fixtures/single-column.expected

if run_tablet tests/fixtures/empty.csv > /tmp/tablet-out.txt 2>&1; then
    fail "empty file must exit 1"
fi
grep -qF "empty file" /tmp/tablet-out.txt || fail "empty file must say so"
echo "OK: empty file exits 1"

if run_tablet tests/fixtures/nope.csv > /tmp/tablet-out.txt 2>&1; then
    fail "missing file must exit 1"
fi
grep -qF "no such file" /tmp/tablet-out.txt || fail "missing file must say so"
echo "OK: missing file exits 1"

OUT="$(run_tablet --help)"
echo "$OUT" | grep -qF "usage: tablet" || fail "--help must print usage"
echo "OK: --help exits 0"

if run_tablet tests/fixtures/simple.csv extra > /tmp/tablet-out.txt 2>&1; then
    fail "too many arguments must exit 1"
fi
echo "OK: too many arguments exits 1"

echo ""
echo "=== 4. crush-pkg check ==="
(cd "$ROOT" && "$CRUSH_PKG" check)

echo ""
echo "ALL TABLET CHECKS PASSED."
