# jpath

Print a value from JSON by dotted path, from a file or stdin. A small
Crush CLI on the stdlib `json` module — the JSON sibling of tq.

```sh
jpath data.json .items[0].name              # bracket path
jpath data.json versions.0.version --raw    # plain string, no quotes
gh --json number,title --jq . | jpath - .number  # stdin in
jpath data.json tags --lines                # one element per line
```

## Behavior

- Input is a file or stdin: `jpath <file> [path]`, `jpath - [path]`
  (stdin), or `jpath` with no arguments at all (stdin, whole document).
  A single argument is always a file — use `-` to query stdin with a
  path.
- The path is dotted segments, with two syntaxes. A leading dot is
  allowed, and segments may carry bracket indexes: `.items[0].name`,
  `items[0]`, bare `[0]` on a top-level array, `a[0][1]`. The v1
  numeric-segment form (`versions.0.version`) still works — brackets
  are a superset. On a map a segment is a key; on an array a segment
  must be all digits and is an index.
- Default output is JSON (v2 change — v1 printed scalars bare):
  strings come back JSON-quoted, objects and arrays as compact JSON
  via `json.stringify` (keys in sorted order).
- `--raw` prints string values bare, without quotes (v1 behavior);
  objects, arrays, numbers, bools, and null are unchanged.
- `--lines` prints arrays one element per line, each element rendered
  as in the current mode (JSON, or bare strings with `--raw`). An empty
  array prints nothing. On a non-array it prints the single value.
- Missing file, missing key, a bad path, a non-numeric segment on an
  array, an out-of-bounds index, or navigating into a scalar prints
  `jpath: error: ...` and exits 1. Loud failure, never silent, never a
  partial answer. Empty stdin is an error (`jpath: error: empty
  input`).
- Invalid JSON is fatal at `json.parse` — try/catch does not catch it,
  so the parser's own `[runtime] json.parse: ...` error prints and the
  process exits 1. That is the invalid-JSON behavior; it is not wrapped.

## Capabilities

`jpath` needs exactly `--fs: fs.exists, fs.read` (see `crush-run caps`).
`io.print` and `io.read_line` are ambient. `json.parse` /
`json.stringify` are ambient stdlib — no dependency, no import. No
network, no other grants. Note: errors print to stdout — 0.13.0 has no
stderr print — so the non-zero exit is what marks a failure.

Stdin works on 0.13.0: `io.read_line` reads one line per call and
returns null at EOF (verified live, no grant needed). One caveat:
crush-run enforces capabilities statically, so the program still
needs `--fs` granted at launch even in stdin mode, because file mode
in the same binary references `fs.*`. A zero-cap stdin-only build
would need a separate binary.

## Limits

- Dotted paths split on `.`; keys containing dots are not addressable.
- Bracket contents must be digits — `items["a.b"]` is not supported.
- A numeric segment on a map is a key, not an index (`{"0": "zero"}`
  answers `0` with `"zero"`). No negative indices.
- Path arguments starting with `-` are treated as options; use a file
  for such keys, or rename them.
- `json.parse` keeps full integer precision (verified live: 2^53+1
  round-trips as int, unlike caison's doubles); numbers print as written.
- `fs.read` is text-only; a non-UTF-8 file fails at read time.

## Tests

```sh
./run-tests.sh
```

Four stages: capability audit, crush-test suite (19 tests), CLI
fixture tests (exact stdout and exit codes, including bracket paths,
`--raw`/`--lines`, and stdin), `crush-pkg check`.

## Publish

Not published yet. When it is: public repo + tag, then a PR to
`nixpt/capsules` adding `packages/jpath.toml` (category `cli`).
