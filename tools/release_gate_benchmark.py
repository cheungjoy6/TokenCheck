"""Reproducible synthetic design-system release gate (no private design data).

A palette edit changes alpha but not red. A correct checker must identify the
semantic and component color/opacity consumers, without flagging red consumers
or components using other palette entries. Timings include a fresh CLI process;
not a comparative benchmark against other tools.
"""
import argparse
import copy
import json
import pathlib
import statistics
import subprocess
import tempfile
import time


def fixture(count):
    base = {f"swatch{i}": {"$type": "color", "$value": {
        "colorSpace": "srgb", "components": [.2, .3, .4], "alpha": .8}}
        for i in range(10)}
    semantic = {f"tone{i}": {"$value": "{palette.swatch%d}" % i} for i in range(10)}
    components, expected = {}, {"semantic.tone0"}
    for i in range(count):
        n = i % 10
        name = f"component{i:04d}"
        components[name] = {
            "fill": {"$value": "{semantic.tone%d}" % n},
            "opacity": {"$type": "number", "$value": {"$ref": f"#/palette/swatch{n}/$value/alpha"}},
            "red": {"$type": "number", "$value": {"$ref": f"#/palette/swatch{n}/$value/components/0"}},
        }
        if n == 0:
            expected.update([f"components.{name}.fill", f"components.{name}.opacity"])
    before = {"palette": base, "semantic": semantic, "components": components}
    after = copy.deepcopy(before)
    after["palette"]["swatch0"]["$value"]["alpha"] = .6
    return before, after, expected


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("native_cli", type=pathlib.Path)
    args = ap.parse_args()
    exe = str(args.native_cli.resolve())
    with tempfile.TemporaryDirectory(prefix="tokencheck-release-") as d:
        root = pathlib.Path(d)
        p, q = root / "before.json", root / "after.json"
        for count in [40, 340, 1000]:
            before, after, expected = fixture(count)
            p.write_text(json.dumps(before), encoding="utf-8")
            q.write_text(json.dumps(after), encoding="utf-8")
            timings = []
            for _ in range(3):
                start = time.perf_counter()
                proc = subprocess.run([exe, str(p), "--diff", str(q)], capture_output=True, text=True, timeout=60)
                timings.append(time.perf_counter() - start)
                assert proc.returncode == 0, (proc.returncode, proc.stderr, proc.stdout[:400])
                result = json.loads(proc.stdout)
                assert result["changed"] == ["palette.swatch0"] and not result["added"] and not result["removed"], result
                assert set(result["impacted"]) == expected, (len(result["impacted"]),len(expected),set(result["impacted"]) ^ expected)
            print(f"{20+3*count:>4} tokens | {len(expected):>3} impacted | 0 false positives/negatives | median {statistics.median(timings)*1000:8.1f} ms")
        # Change one dependent pointer to a missing field: invalid releases fail
        # rather than presenting a misleadingly clean impact summary.
        after["components"]["component0000"]["opacity"]["$value"]["$ref"] = "#/palette/swatch0/$value/missing"
        q.write_text(json.dumps(after), encoding="utf-8")
        proc = subprocess.run([exe, str(p), "--diff", str(q)], capture_output=True, text=True, timeout=60)
        assert proc.returncode == 1, (proc.returncode,proc.stdout[:500],proc.stderr)
        diagnostics = json.loads(proc.stdout)
        assert diagnostics["after"] and not diagnostics["before"], diagnostics
        print("Broken-pointer release correctly blocked (exit 1); before valid, after invalid.")

if __name__ == "__main__":
    main()
