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

# Stdin form: same run, but stdin is inherited from the caller (a pipe
# or a redirected fixture) instead of /dev/null.
run_jpath_stdin() {
    "$CRUSH_RUN" run --fs --fs-root "$ROOT" --max-steps 50000000 "$ROOT/src/jpath.crush" -- "$@"
}

echo "=== 1. Capability audit on src/jpath.crush ==="
CAPS_OUT="$("$CRUSH_RUN" caps "$ROOT/src/jpath.crush")"
echo "$CAPS_OUT"
echo "$CAPS_OUT" | grep -qE -- "--fs(-read-only)?: fs\.exists, fs\.read" \
    || fail "caps must list exactly fs.exists, fs.read"
echo "$CAPS_OUT" | grep -qF -- "--polyglot" \
    && fail "caps must not list polyglot"
echo "OK: jpath needs only fs.exists, fs.read"

echo ""
echo "=== 2. Running tests/test_jpath.crush (powered by crush-test) ==="
"$CRUSH_RUN" run -L "$ROOT/src" -L "$CRUSH_TEST_SRC" --max-steps 50000000 "$ROOT/tests/test_jpath.crush" < /dev/null

echo ""
echo "=== 3. CLI fixture tests ==="
# Default output is JSON: strings come back quoted (v2 change; v1
# printed them bare — use --raw for that).
OUT="$(run_jpath tests/fixtures/sample.json name)"
[ "$OUT" = '"demo"' ] || fail "scalar query must print \"demo\" (got: $OUT)"
echo "OK: scalar query (JSON default)"

OUT="$(run_jpath tests/fixtures/sample.json name --raw)"
[ "$OUT" = "demo" ] || fail "--raw scalar query must print demo (got: $OUT)"
echo "OK: scalar query --raw"

OUT="$(run_jpath tests/fixtures/sample.json nested)"
[ "$OUT" = '{"x":1}' ] || fail "nested object query must print {\"x\":1} (got: $OUT)"
echo "OK: nested object query"

OUT="$(run_jpath tests/fixtures/versions.json versions.0.version)"
[ "$OUT" = '"0.1.0"' ] || fail "array-index query must print \"0.1.0\" (got: $OUT)"
echo "OK: array-index query"

OUT="$(run_jpath tests/fixtures/versions.json versions.1.tag --raw)"
[ "$OUT" = "v0.1.1" ] || fail "--raw array-index query must print v0.1.1 (got: $OUT)"
echo "OK: array-index query --raw"

OUT="$(run_jpath tests/fixtures/sample.json tags)"
[ "$OUT" = '["a","b"]' ] || fail "array query must print [\"a\",\"b\"] (got: $OUT)"
echo "OK: array query"

OUT="$(run_jpath tests/fixtures/sample.json)"
[ "$OUT" = '{"count":3,"flag":true,"name":"demo","nested":{"x":1},"nothing":null,"ratio":1.5,"tags":["a","b"]}' ] || fail "whole-doc query must print the compact document (got: $OUT)"
echo "OK: whole-document query"

OUT="$(run_jpath tests/fixtures/items.json .items[0].name)"
[ "$OUT" = '"alpha"' ] || fail "bracket query must print \"alpha\" (got: $OUT)"
echo "OK: bracket query .items[0].name"

OUT="$(run_jpath tests/fixtures/items.json items[1].name --raw)"
[ "$OUT" = "beta" ] || fail "bracket query --raw must print beta (got: $OUT)"
echo "OK: bracket query --raw"

OUT="$(run_jpath tests/fixtures/items.json matrix[1][0])"
[ "$OUT" = "3" ] || fail "double-bracket query must print 3 (got: $OUT)"
echo "OK: double-bracket query matrix[1][0]"

OUT="$(run_jpath tests/fixtures/arr.json '[1]')"
[ "$OUT" = '"y"' ] || fail "bare index query must print \"y\" (got: $OUT)"
echo "OK: bare index query [1]"

OUT="$(run_jpath tests/fixtures/sample.json tags --lines)"
[ "$OUT" = $'"a"\n"b"' ] || fail "--lines array query must print one element per line (got: $OUT)"
echo "OK: --lines array query"

OUT="$(run_jpath tests/fixtures/sample.json tags --lines --raw)"
[ "$OUT" = $'a\nb' ] || fail "--lines --raw array query must print bare lines (got: $OUT)"
echo "OK: --lines --raw array query"

OUT="$(run_jpath tests/fixtures/items.json empty --lines)"
[ "$OUT" = "" ] || fail "--lines on an empty array must print nothing (got: $OUT)"
echo "OK: --lines on an empty array"

OUT="$(run_jpath tests/fixtures/sample.json name --lines)"
[ "$OUT" = '"demo"' ] || fail "--lines on a scalar must print one line (got: $OUT)"
echo "OK: --lines on a scalar"

if run_jpath tests/fixtures/sample.json capsule.nope > /tmp/jpath-out.txt 2>&1; then
    fail "missing key must exit 1"
fi
grep -qF "missing key: capsule.nope" /tmp/jpath-out.txt || fail "missing key must say which key"
echo "OK: missing key exits 1"

if run_jpath tests/fixtures/items.json 'items[9].name' > /tmp/jpath-out.txt 2>&1; then
    fail "bracket out-of-bounds must exit 1"
fi
grep -qF "index out of bounds: 9" /tmp/jpath-out.txt || fail "bracket out-of-bounds must say so"
echo "OK: bracket out-of-bounds exits 1"

if run_jpath tests/fixtures/items.json 'items[]' > /tmp/jpath-out.txt 2>&1; then
    fail "bad bracket path must exit 1"
fi
grep -qF "expected an index in brackets" /tmp/jpath-out.txt || fail "bad bracket path must say so"
echo "OK: bad bracket path exits 1"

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

if run_jpath tests/fixtures/sample.json name --bogus > /tmp/jpath-out.txt 2>&1; then
    fail "unknown option must exit 1"
fi
grep -qF "unknown option: --bogus" /tmp/jpath-out.txt || fail "unknown option must say so"
echo "OK: unknown option exits 1"

echo ""
echo "=== 3b. Stdin fixture tests ==="
OUT="$(run_jpath_stdin - name < "$ROOT/tests/fixtures/sample.json")"
[ "$OUT" = '"demo"' ] || fail "stdin scalar query must print \"demo\" (got: $OUT)"
echo "OK: stdin scalar query"

OUT="$(run_jpath_stdin - .items[0].name --raw < "$ROOT/tests/fixtures/items.json")"
[ "$OUT" = "alpha" ] || fail "stdin bracket query --raw must print alpha (got: $OUT)"
echo "OK: stdin bracket query --raw"

OUT="$(run_jpath_stdin - .items[1].name < "$ROOT/tests/fixtures/items.json")"
[ "$OUT" = '"beta"' ] || fail "stdin bracket query must print \"beta\" (got: $OUT)"
echo "OK: stdin bracket query"

OUT="$(run_jpath_stdin - tags --lines < "$ROOT/tests/fixtures/sample.json")"
[ "$OUT" = $'"a"\n"b"' ] || fail "stdin --lines query must print one element per line (got: $OUT)"
echo "OK: stdin --lines query"

OUT="$(run_jpath_stdin < "$ROOT/tests/fixtures/sample.json")"
[ "$OUT" = '{"count":3,"flag":true,"name":"demo","nested":{"x":1},"nothing":null,"ratio":1.5,"tags":["a","b"]}' ] || fail "stdin no-arg query must print the whole document (got: $OUT)"
echo "OK: stdin whole-document query"

if run_jpath_stdin - name < /dev/null > /tmp/jpath-out.txt 2>&1; then
    fail "empty stdin must exit 1"
fi
grep -qF "empty input" /tmp/jpath-out.txt || fail "empty stdin must say so"
echo "OK: empty stdin exits 1"

if run_jpath_stdin - name < "$ROOT/tests/fixtures/bad.json" > /tmp/jpath-out.txt 2>&1; then
    fail "invalid JSON on stdin must exit 1"
fi
grep -qF "json.parse" /tmp/jpath-out.txt || fail "invalid JSON on stdin must show the parser error"
echo "OK: invalid JSON on stdin exits 1"

echo ""
echo "=== 4. crush-pkg check ==="
(cd "$ROOT" && "$CRUSH_PKG" check)

echo ""
echo "ALL JPATH CHECKS PASSED."
