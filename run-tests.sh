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

# Run tablet with stdin from a file (first arg) and the rest as CLI args.
run_tablet_stdin() {
    local stdin_file="$1"; shift
    "$CRUSH_RUN" run -L "$TEXT_SRC" --fs --fs-root "$ROOT" --max-steps 50000000 "$ROOT/src/tablet.crush" -- "$@" < "$stdin_file"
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

# Same, but with extra CLI flags before the fixture (flags given as one
# string, split by the shell).
check_table_flags() {
    local flags="$1" fixture="$2" expected="$3"
    # shellcheck disable=SC2086
    run_tablet $flags "$fixture" > /tmp/tablet-out.txt
    if ! diff -u "$ROOT/$expected" /tmp/tablet-out.txt > /tmp/tablet-diff.txt; then
        echo "--- diff ($flags $fixture vs $expected):" >&2
        cat /tmp/tablet-diff.txt >&2
        fail "table output for $flags $fixture differs from $expected"
    fi
    echo "OK: $flags $fixture"
}

check_table_stdin() {
    local stdin_file="$1" expected="$2"; shift 2
    run_tablet_stdin "$stdin_file" "$@" > /tmp/tablet-out.txt
    if ! diff -u "$ROOT/$expected" /tmp/tablet-out.txt > /tmp/tablet-diff.txt; then
        echo "--- diff (stdin $stdin_file $* vs $expected):" >&2
        cat /tmp/tablet-diff.txt >&2
        fail "table output for stdin $stdin_file $* differs from $expected"
    fi
    echo "OK: stdin $stdin_file $*"
}

# Expect a tablet invocation to fail with a message containing $2.
expect_error() {
    local want="$1"; shift
    if run_tablet "$@" > /tmp/tablet-out.txt 2>&1; then
        fail "tablet $* must exit 1"
    fi
    grep -qF -- "$want" /tmp/tablet-out.txt || fail "tablet $* must say '$want' (got: $(cat /tmp/tablet-out.txt))"
    echo "OK: tablet $* exits 1 ($want)"
}

echo "=== 1. Capability audit on src/tablet.crush ==="
CAPS_OUT="$("$CRUSH_RUN" caps -L "$TEXT_SRC" "$ROOT/src/tablet.crush")"
echo "$CAPS_OUT"
echo "$CAPS_OUT" | grep -qE -- "--fs(-read-only)?: fs\.exists, fs\.read" \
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
check_table tests/fixtures/simple.tsv tests/fixtures/simple-tsv.expected
check_table tests/fixtures/rows.json tests/fixtures/rows.expected
check_table tests/fixtures/rows-mixed.json tests/fixtures/rows-mixed.expected
check_table_flags "--markdown" tests/fixtures/simple.csv tests/fixtures/simple.md.expected
check_table_flags "--markdown" tests/fixtures/rows.json tests/fixtures/simple.md.expected
check_table_flags "--cols city,name" tests/fixtures/simple.csv tests/fixtures/cols.expected
check_table_flags "--sort age" tests/fixtures/sort.csv tests/fixtures/sort.expected
check_table_flags "--max-width 4" tests/fixtures/simple.csv tests/fixtures/maxwidth.expected
check_table_flags "--format tsv" tests/fixtures/data tests/fixtures/data-tsv.expected
check_table_flags "--markdown --cols city,name" tests/fixtures/simple.csv tests/fixtures/cols.md.expected
check_table_stdin "$ROOT/tests/fixtures/simple.csv" tests/fixtures/simple.expected -
check_table_stdin "$ROOT/tests/fixtures/simple.csv" tests/fixtures/simple.expected
check_table_stdin "$ROOT/tests/fixtures/rows.json" tests/fixtures/rows.expected --format json -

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

if run_tablet_stdin /dev/null > /tmp/tablet-out.txt 2>&1; then
    fail "empty stdin must exit 1"
fi
grep -qF "empty input" /tmp/tablet-out.txt || fail "empty stdin must say so"
echo "OK: empty stdin exits 1"

OUT="$(run_tablet --help)"
echo "$OUT" | grep -qF "usage: tablet" || fail "--help must print usage"
echo "OK: --help exits 0"

if run_tablet tests/fixtures/simple.csv extra > /tmp/tablet-out.txt 2>&1; then
    fail "too many arguments must exit 1"
fi
echo "OK: too many arguments exits 1"

expect_error "unknown column: nope" --cols nope tests/fixtures/simple.csv
expect_error "unknown column: nope" --sort nope tests/fixtures/simple.csv
expect_error "must be a number >= 1" --max-width abc tests/fixtures/simple.csv
expect_error "must be a number >= 1" --max-width 0 tests/fixtures/simple.csv
expect_error "unknown format" --format yaml tests/fixtures/simple.csv
expect_error "--format needs a value" --format
expect_error "unknown option" --bogus tests/fixtures/simple.csv
expect_error "not a JSON array" tests/fixtures/notarray.json
expect_error "JSON rows must be objects" tests/fixtures/nonobject.json

# Invalid JSON is fatal in 0.13.0 (json.parse has no catchable error):
# the VM exits 1 without the `tablet: error:` prefix. Pin the exit
# code only, so the limitation stays visible instead of silent.
if run_tablet tests/fixtures/bad.json > /tmp/tablet-out.txt 2>&1; then
    fail "invalid JSON must exit 1"
fi
echo "OK: invalid JSON exits 1 (fatal, no clean error — known 0.13.0 limit)"

echo ""
echo "=== 4. crush-pkg check ==="
(cd "$ROOT" && "$CRUSH_PKG" check)

echo ""
echo "ALL TABLET CHECKS PASSED."
