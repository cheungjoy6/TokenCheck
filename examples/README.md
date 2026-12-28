# Examples

Each file is a small DTCG design-token document demonstrating one behaviour.
Run them all with:

```bash
moon build cmd/main --target native
python3 tools/check_examples.py _build/native/debug/build/cmd/main/main.exe
```

| File | Demonstrates | Expected result |
| --- | --- | --- |
| `valid.tokens.json` | A base color and a whole-token alias | Clean, exit 0 |
| `broken.tokens.json` | Alias to a missing token plus an alias cycle | `missing_reference` and `alias_cycle`, exit 1 |
| `pointer.tokens.json` | JSON Pointer reference to one color component | Clean, exit 0 |
| `updated.tokens.json` | `valid` with the base color changed | `--diff` flags the alias consumer |
| `palette-before.tokens.json` | Color with alpha 1, opacity consumers, red-channel reference | Baseline for the property-level diff |
| `palette-after.tokens.json` | Same palette with alpha 0.75 | `--diff` flags opacity consumers, not the red-channel token |
