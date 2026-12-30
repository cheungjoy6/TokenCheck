# TokenCheck usage

TokenCheck is a native CLI. Build and run it with the MoonBit toolchain:

```bash
moon run cmd/main --target native -- <design-tokens.json>
moon run cmd/main --target native -- <design-tokens.json> --impact <token-path>
moon run cmd/main --target native -- <before.json> --diff <after.json>
moon run cmd/main --target native -- --help     # full usage, exit 0
moon run cmd/main --target native -- --version  # prints version, exit 0
```

## Check a token file

```bash
moon run cmd/main --target native -- examples/valid.tokens.json
# []

moon run cmd/main --target native -- examples/broken.tokens.json
# [
#   { "code": "missing_reference", "path": "color.text",
#     "detail": "color.missing" },
#   { "code": "alias_cycle", "path": "b", "detail": "a" }
# ]
```

Diagnostics are printed as JSON. Exit codes:

| Code | Meaning |
| --- | --- |
| 0 | No problems found in the supported profile |
| 1 | One or more diagnostics, or a release diff that must be blocked |
| 2 | Input or argument error |

## Impact analysis

`--impact <token-path>` lists the tokens that depend on the given token,
following whole-token aliases and JSON Pointer property references:

```bash
moon run cmd/main --target native -- examples/valid.tokens.json --impact color.base
```

Only existing changes are traversed; an unknown path does not seed the
graph.

## Release diff

`--diff <after.json>` compares two token files and separately reports
source edits and unchanged-but-affected tokens. Impact is traced at
property granularity: in `examples/palette-before.tokens.json` →
`examples/palette-after.tokens.json` only the base color's alpha changes,
so the opacity consumers are flagged while the token referencing the red
channel (`components/0`) is not.

```bash
moon run cmd/main --target native -- \
  examples/palette-before.tokens.json \
  --diff examples/palette-after.tokens.json
```

Metadata such as descriptions, extensions and deprecation status is not
compared.

## Supported profile

TokenCheck implements a strict subset of the stable DTCG 2025.10 format.
Unsupported constructs — node-level reference objects outside a token's
value, group extensions, remote / non-value / percent-encoded JSON
Pointer targets — are rejected with diagnostics instead of being silently
ignored. See the README for the exact scope.
