# jpath

Print a value from a JSON file by dotted path. A small Crush CLI on the
stdlib `json` module — the JSON sibling of tq.

```sh
jpath data.json name                 # demo
jpath data.json versions.0.version   # array indexing works
jpath data.json                      # the whole document
jpath --help                         # usage
```

## Behavior

- The path is dotted segments. On a map a segment is a key; on an
  array a segment must be all digits and is an index — so
  `versions.0.version` works, where tq cannot index arrays at all.
- Scalars print bare: strings as-is, numbers and bools and null via
  `conv.to_str`.
- Objects and arrays print via `json.stringify` (one line, compact JSON,
  keys in document order).
- Missing file, missing key, a non-numeric segment on an array, an
  out-of-bounds index, or navigating into a scalar prints
  `jpath: error: ...` and exits 1. Loud failure, never silent, never a
  partial answer.
- Invalid JSON is fatal at `json.parse` — try/catch does not catch it,
  so the parser's own `[runtime] json.parse: ...` error prints and the
  process exits 1. That is the invalid-JSON behavior; it is not wrapped.

## Capabilities

`jpath` needs exactly `--fs: fs.exists, fs.read` (see `crush-run caps`).
`io.print` is ambient. `json.parse` / `json.stringify` are ambient
stdlib — no dependency, no import. No network, no other grants. Note:
errors print to stdout — 0.13.0 has no stderr print — so the non-zero
exit is what marks a failure.

## Limits

- Dotted paths split on `.`; keys containing dots are not addressable.
- A numeric segment on a map is a key, not an index (`{"0": "zero"}`
  answers `0` with `"zero"`). No negative indices.
- `json.parse` keeps full integer precision (verified live: 2^53+1
  round-trips as int, unlike caison's doubles); numbers print as written.
- `fs.read` is text-only; a non-UTF-8 file fails at read time.

## Tests

```sh
./run-tests.sh
```

Four stages: capability audit, crush-test suite, CLI fixture tests
(exact stdout and exit codes, including array-index queries),
`crush-pkg check`.

## Publish

Not published yet. When it is: public repo + tag, then a PR to
`nixpt/capsules` adding `packages/jpath.toml` (category `cli`).
