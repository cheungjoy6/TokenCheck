#!/usr/bin/env python3
"""End-to-end checks for the bundled examples.

Usage:
    moon build cmd/main --target native
    python3 tools/check_examples.py _build/native/debug/build/cmd/main/main.exe

Asserts exit codes and key diagnostics for every file in examples/, so the
examples in the README cannot silently drift from the CLI's behaviour.
"""

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
EXAMPLES = ROOT / "examples"


def run(exe: str, *args: str) -> tuple[int, object]:
    proc = subprocess.run(
        [exe, *args], capture_output=True, text=True, cwd=ROOT, check=False
    )
    try:
        return proc.returncode, json.loads(proc.stdout)
    except json.JSONDecodeError:
        raise AssertionError(
            f"non-JSON output for {args}: exit={proc.returncode} "
            f"stdout={proc.stdout!r} stderr={proc.stderr!r}"
        ) from None


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__)
        return 2
    exe = str(Path(sys.argv[1]).resolve())

    code, out = run(exe, "examples/valid.tokens.json")
    assert code == 0 and out == [], (code, out)

    code, out = run(exe, "examples/pointer.tokens.json")
    assert code == 0 and out == [], (code, out)

    code, out = run(exe, "examples/broken.tokens.json")
    codes = {d["code"] for d in out}
    assert code == 1 and {"missing_reference", "alias_cycle"} <= codes, (code, out)

    code, out = run(
        exe, "examples/valid.tokens.json", "--impact", "color.base"
    )
    assert code == 0 and "color.text" in json.dumps(out), (code, out)

    code, out = run(
        exe,
        "examples/palette-before.tokens.json",
        "--diff",
        "examples/palette-after.tokens.json",
    )
    text = json.dumps(out)
    assert code == 0, (code, out)
    # Only alpha changed: opacity consumers are impacted, the red-channel
    # token (which references components/0) must not be flagged.
    assert "overlay-opacity" in text and "dialog-opacity" in text, out
    assert "red-channel" not in text, out

    print("examples OK: valid/pointer clean, broken diagnosed, "
          "impact and property-level diff as documented")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
