"""Publish one validated 3x3 group from a 5x5 staging area into a NEW directory."""
from pathlib import Path
import tempfile
import argparse
import nbtlib


def publish(source, target, x, z):
    if target.exists() or target.is_symlink():
        raise FileExistsError(target)
    seed = int((source / "seed").read_text())
    with tempfile.TemporaryDirectory(dir=target.parent) as temp:
        out = Path(temp) / "group"
        out.mkdir()
        for dx in range(-2,3):
            for dz in range(-2,3):
                cx, cz = x+dx, z+dz
                path = source / f"{cx}.{cz}.nbt.gz"
                tag = nbtlib.load(path)
                if (tag["xPos"],tag["zPos"]) != (cx,cz) or tag["DataVersion"] != 3955 or tag["Status"] != "minecraft:full" or not tag["sections"]:
                    raise ValueError(f"Invalid terrain {path}")
                if max(abs(dx),abs(dz)) > 1:
                    continue
                structures = tag["structures"]
                if tag["block_entities"] or structures["starts"] or structures["References"]:
                    raise ValueError(f"Complex terrain excluded at {cx},{cz}")
                (out / path.name).write_bytes(path.read_bytes())
        (out / "seed").write_text(str(seed))
        (out / "ready").write_text(f"{x} {z}")
        out.rename(target)


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("source",type=Path)
    cli.add_argument("target",type=Path)
    cli.add_argument("x",type=int)
    cli.add_argument("z",type=int)
    a = cli.parse_args()
    publish(a.source,a.target,a.x,a.z)
