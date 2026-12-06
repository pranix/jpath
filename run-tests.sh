#!/usr/bin/env bash
# Runs the jpath checks: capability audit, crush-test suite, CLI fixture
# tests, crush-pkg check. Expects a crush 0.13.0 toolchain (or set
# CRUSH_BIN) and a crush-test checkout (or set CRUSH_TEST_SRC).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
CRUSH_BIN="${CRUSH_BIN:-$HOME/workspace/crush-bin/crush-0.13.0-x86_64-unknown-linux-gnu}"
CRUSH_RUN="${CRUSH_RUN:-$CRUSH_BIN/crush-run}"
CRUSH_PKG="${CRUSH_PKG:-$CRUSH_BIN/crush-pkg}"
CRUSH_TEST_SRC="${CRUSH_TEST_SRC:-$HOME/workspace/crush-test/src}"

fail() { echo "FAIL: $*" >&2; exit 1; }

run_jpath() {
    "$CRUSH_RUN" run --fs --fs-root "$ROOT" --max-steps 50000000 "$ROOT/src/jpath.crush" -- "$@" < /dev/null
}

echo "=== 1. Capability audit on src/jpath.crush ==="
CAPS_OUT="$("$CRUSH_RUN" caps "$ROOT/src/jpath.crush")"
echo "$CAPS_OUT"
echo "$CAPS_OUT" | grep -qF -- "--fs: fs.exists, fs.read" \
    || fail "caps must list exactly fs.exists, fs.read"
echo "$CAPS_OUT" | grep -qF -- "--polyglot" \
    && fail "caps must not list polyglot"
echo "OK: jpath needs only fs.exists, fs.read"

echo ""
echo "=== 2. Running tests/test_jpath.crush (powered by crush-test) ==="
"$CRUSH_RUN" run -L "$ROOT/src" -L "$CRUSH_TEST_SRC" --max-steps 50000000 "$ROOT/tests/test_jpath.crush" < /dev/null

echo ""
echo "=== 3. CLI fixture tests ==="
OUT="$(run_jpath tests/fixtures/sample.json name)"
[ "$OUT" = "demo" ] || fail "scalar query must print demo (got: $OUT)"
echo "OK: scalar query"

OUT="$(run_jpath tests/fixtures/sample.json nested)"
[ "$OUT" = '{"x":1}' ] || fail "nested object query must print {\"x\":1} (got: $OUT)"
echo "OK: nested object query"

OUT="$(run_jpath tests/fixtures/versions.json versions.0.version)"
[ "$OUT" = "0.1.0" ] || fail "array-index query must print 0.1.0 (got: $OUT)"
echo "OK: array-index query"

OUT="$(run_jpath tests/fixtures/versions.json versions.1.tag)"
[ "$OUT" = "v0.1.1" ] || fail "array-index query must print v0.1.1 (got: $OUT)"
echo "OK: second array-index query"

OUT="$(run_jpath tests/fixtures/sample.json tags)"
[ "$OUT" = '["a","b"]' ] || fail "array query must print [\"a\",\"b\"] (got: $OUT)"
echo "OK: array query"

OUT="$(run_jpath tests/fixtures/sample.json)"
[ "$OUT" = '{"count":3,"flag":true,"name":"demo","nested":{"x":1},"nothing":null,"ratio":1.5,"tags":["a","b"]}' ] || fail "whole-doc query must print the compact document (got: $OUT)"
echo "OK: whole-document query"

if run_jpath tests/fixtures/sample.json capsule.nope > /tmp/jpath-out.txt 2>&1; then
    fail "missing key must exit 1"
fi
grep -qF "missing key: capsule.nope" /tmp/jpath-out.txt || fail "missing key must say which key"
echo "OK: missing key exits 1"

if run_jpath tests/fixtures/nope.json name > /tmp/jpath-out.txt 2>&1; then
    fail "missing file must exit 1"
fi
grep -qF "no such file" /tmp/jpath-out.txt || fail "missing file must say so"
echo "OK: missing file exits 1"

if run_jpath tests/fixtures/bad.json name > /tmp/jpath-out.txt 2>&1; then
    fail "invalid JSON must exit 1"
fi
grep -qF "json.parse" /tmp/jpath-out.txt || fail "invalid JSON must show the parser error"
echo "OK: invalid JSON exits 1"

OUT="$(run_jpath --help)"
echo "$OUT" | grep -qF "usage: jpath" || fail "--help must print usage"
echo "OK: --help exits 0"

if run_jpath tests/fixtures/sample.json name extra > /tmp/jpath-out.txt 2>&1; then
    fail "too many arguments must exit 1"
fi
echo "OK: too many arguments exits 1"

echo ""
echo "=== 4. crush-pkg check ==="
(cd "$ROOT" && "$CRUSH_PKG" check)

echo ""
echo "ALL JPATH CHECKS PASSED."
