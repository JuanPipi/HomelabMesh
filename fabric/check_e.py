"""Integration checks against a stopped single-worker reference."""
from pathlib import Path
import argparse
import json
import tempfile
import zipfile
from assemble import owner, TARGETS, KINDS, digest, merge, record, verify


def decode(container, size):
    palette = [json.dumps(item.unpack(), sort_keys=True) for item in container["palette"]]
    if len(palette) == 1:
        return [palette[0]] * size
    bits = max(4 if size == 4096 else 1, (len(palette)-1).bit_length())
    width = 64 // bits
    words = container["data"]
    return [palette[(int(words[i//width]) >> ((i%width)*bits)) & ((1<<bits)-1)]
            for i in range(size)]


def compare_sections(left, right):
    def sections(chunk):
        return {int(s["Y"]): s for s in chunk["sections"] if "block_states" in s}
    a, b = sections(left), sections(right)
    if a.keys() != b.keys():
        raise ValueError("Section heights differ")
    changes = 0
    for y in a:
        for key, size in (("block_states", 4096), ("biomes", 64)):
            if a[y][key] == b[y][key]:
                continue
            first, second = (decode(s[y][key], size) for s in (a,b))
            if key == "biomes" and first != second:
                raise ValueError(f"Biome difference at section {y}")
            changes += sum(x != z for x,z in zip(first,second))
    return changes


def check(output, reference, workers=None):
    verify(output, False)
    counts = dict.fromkeys(KINDS, 0)
    starts = 0
    differences = {}
    for x,z in TARGETS:
        source = workers[owner(x,z)] if workers else reference
        for kind in KINDS:
            a = record(output, kind, x, z)
            b = record(source, kind, x, z)
            if a is not None:
                counts[kind] += 1
            if kind == "region":
                starts += len(a["structures"]["starts"])
                for key in ("structures", "block_entities"):
                    if a[key] != b[key]:
                        raise ValueError(f"Difference at {x},{z}: {key}")
                changed = compare_sections(a,b)
                if changed:
                    differences[x,z] = changed
            elif a != b:
                raise ValueError(f"Difference at {x},{z}: {kind}")
    print(counts, "structure starts", starts)
    if differences:
        raise ValueError(f"{sum(differences.values())} changed blocks: {differences}")
    print("Match")


def failures(base, bundles):
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        damaged = root / "damaged.zip"
        damaged.write_bytes(bundles[0][0].read_bytes()[:-1])
        missing = root / "missing.zip"
        with zipfile.ZipFile(bundles[0][0]) as original, zipfile.ZipFile(missing, "x") as target:
            for name in original.namelist()[1:]:
                target.writestr(name, original.read(name))
        cases = {
            "lost worker": bundles[:2],
            "wrong owner": [bundles[1], *bundles[1:]],
            "transfer damage": [(damaged, bundles[0][1]), *bundles[1:]],
            "missing record": [(missing, digest(missing)), *bundles[1:]],
        }
        for case, inputs in cases.items():
            try:
                merge(base, root / "output", inputs)
            except ValueError as exc:
                if (root / "output").exists():
                    raise AssertionError("Partial output published")
                print(case, "rejected:", exc)
            else:
                raise AssertionError(case)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("reference", type=Path, nargs="?")
    parser.add_argument("--workers", type=Path, nargs=3)
    parser.add_argument("--negative", nargs=4, metavar=("BASE", "A", "B", "C"), type=Path)
    args = parser.parse_args()
    if bool(args.workers) == bool(args.reference):
        parser.error("Select a reference or three worker worlds")
    check(args.output, args.reference, args.workers)
    if args.negative:
        failures(args.negative[0], [(p, digest(p)) for p in args.negative[1:]])
