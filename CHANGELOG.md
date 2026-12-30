# Changelog

## Unreleased

- CLI: `--help` / `-h` prints full usage (modes, exit codes, examples) and
  `--version` / `-V` prints the version; invalid arguments now show the
  full help before exiting with code 2.
- Tests: 11 new edge cases (deep alias chains, self-alias cycle, nested
  missing-reference paths, malformed aliases, missing/invalid `$type`,
  token/group mixing, root token, empty document, multi-change impact
  deduplication, identical-file diff) — 39 unit tests in total.
- Docs: README/USAGE updated for the new flags and test count; CI platform
  description corrected to Linux and Windows, with macOS arm64 pending
  runner capacity.

## 0.1.0

- Reference-integrity checking for a strict subset of the stable
  DTCG 2025.10 design-token JSON format: missing whole-token aliases,
  alias cycles, declared/inferred alias type mismatches, invalid
  token/group shape and unrecognized types.
- Document-local JSON Pointer reference objects indexed and checked for
  missing targets and property-level cycles.
- `--impact` change-impact analysis following aliases and property
  references.
- `--diff` release comparison separating source edits from
  unchanged-but-affected tokens at property granularity.
- 28 unit tests, 128 deterministic end-to-end regression comparisons and a
  release-gate scenario at 140 / 1,040 / 3,020-token scale.
- CI on Linux, macOS and Windows (`moon check`, format check,
  `moon test --target all` debug and release).
