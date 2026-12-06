# jpath

Print a value from a JSON file by dotted path. A small Crush CLI on the
stdlib `json` module — the JSON sibling of tq.

```sh
jpath data.json name            # demo
jpath data.json versions.0.version   # array indexing works
jpath data.json                 # the whole document
```

Under construction — see the `pheobe/jpath` branch.
