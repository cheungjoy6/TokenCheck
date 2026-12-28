# Changelog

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
