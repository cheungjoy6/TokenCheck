"""Exercise TokenCheck's compiled native CLI against an independent value evaluator.

No third-party libraries. Only generates original, acyclic supported-profile
fixtures. The oracle evaluates literal results, not the implementation's graph.
The consumer relationships are held fixed in each before/after pair.
"""
import argparse
import itertools
import json
from pathlib import Path
import random
import subprocess
import tempfile

def unwrap(tokens, value):
    if isinstance(value, str) and value.startswith("{") and value.endswith("}"):
        return unwrap(tokens, tokens[value[1:-1]]["$value"])
    if isinstance(value, dict) and "$ref" in value:
        owner, _, *parts = value["$ref"][2:].split("/")
        target = tokens[owner]["$value"]
        for key in parts:
            target = target[int(key)] if isinstance(target, list) else target[key]
        return unwrap(tokens, target)
    if isinstance(value, dict):
        return {k: unwrap(tokens, v) for k, v in value.items()}
    if isinstance(value, list):
        return [unwrap(tokens, v) for v in value]
    return value

def make_case(seed):
    rng = random.Random(seed)
    doc = {"base": {"$type": "color", "$value": {"colorSpace":"srgb",
            "components":[0.2,0.3,0.4], "alpha":0.8}}}
    numbers = []
    swatches = ["base"]
    for i in range(18):
        key = f"t{i}"
        pick = rng.randrange(4)
        if pick == 0 or (pick == 1 and not numbers):
            prop = rng.choice(["alpha", "components/0", "components/1", "components/2"])
            doc[key] = {"$type":"number", "$value":{"$ref":f"#/base/$value/{prop}"}}
            numbers.append(key)
        elif pick == 1:
            doc[key] = {"$value":"{" + rng.choice(numbers) + "}"}
            numbers.append(key)
        elif pick == 2:
            doc[key] = {"$value":"{" + rng.choice(swatches) + "}"}
            swatches.append(key)
        else:
            doc[key] = {"$type":"number", "$value": rng.randint(1,10)}
            numbers.append(key)
    return doc

def cli_diff(exe, root, before, after):
    p, q = root/"before.json", root/"after.json"
    p.write_text(json.dumps(before),encoding="utf-8")
    q.write_text(json.dumps(after),encoding="utf-8")
    proc = subprocess.run([str(exe),str(p),"--diff",str(q)],capture_output=True,text=True,timeout=10)
    assert proc.returncode == 0, (proc.returncode,proc.stdout,proc.stderr)
    return json.loads(proc.stdout)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("native_cli",type=Path)
    args=parser.parse_args()
    count=0
    with tempfile.TemporaryDirectory(prefix="tokencheck-oracle-") as d:
        for seed, prop in itertools.product(range(32),range(4)):
            old=make_case(seed)
            new=json.loads(json.dumps(old))
            value=new["base"]["$value"]
            if prop < 3:
                value["components"][prop]=0.91
            else:
                value["alpha"]=0.7
            expected={k for k in old if k!="base" and
                      unwrap(old,old[k]["$value"]) != unwrap(new,new[k]["$value"])}
            got=cli_diff(args.native_cli.resolve(),Path(d),old,new)
            assert got["changed"] == ["base"] and not got["added"] and not got["removed"], got
            assert set(got["impacted"]) == expected,(seed,prop,got,expected)
            count+=1
    print(f"passed {count}/{count} end-to-end CLI comparisons (32 seeded graphs × 4 edits)")
if __name__=="__main__":
    main()
