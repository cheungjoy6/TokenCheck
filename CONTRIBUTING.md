# Contributing

TokenCheck is developed in the open for the MoonBit hackathon. Issues and
pull requests are welcome.

## Development

```bash
moon fmt
moon check --target native --deny-warn
moon test --target all --deny-warn
moon build cmd/main --target native
python3 tools/check_examples.py _build/native/debug/build/cmd/main/main.exe
python3 tools/regression_cli.py _build/native/debug/build/cmd/main/main.exe
python3 tools/release_gate_benchmark.py _build/native/debug/build/cmd/main/main.exe
```

## Scope

The checker intentionally implements a strict subset of the stable
DTCG 2025.10 format. Unsupported constructs are rejected with diagnostics
rather than silently ignored. Changes that widen the supported profile
should come with unit tests and, where behaviour is observable through the
CLI, an example under `examples/`.

## Commits

Keep commits small and descriptive, and keep `moon fmt` clean — CI checks
formatting, `moon check` and the full test suite on Linux, macOS and
Windows.
