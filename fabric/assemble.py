"""Phase E, offline only. Trusted disposable worlds, zlib Anvil, 16 chunks."""
import argparse
import hashlib
import json
import shutil
import tempfile
import zipfile
from pathlib import Path

import nbtlib
from verify import read_chunk, verify

KINDS = ("region", "entities", "poi")
TARGETS = [(x, z) for z in range(1022, 1026) for x in range(1022, 1026)]


def owner(x, z):
    return ((z // 32 - 31) * 2 + x // 32 - 31) % 3


def settings(world):
    level = nbtlib.load(world / "level.dat")["Data"]
    if level["DataVersion"] != 3955:
        raise ValueError("Expected Minecraft 1.21.1")
    return json.dumps(level["WorldGenSettings"].unpack(), sort_keys=True)


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def record(world, kind, x, z):
    path = world / kind / f"r.{x//32}.{z//32}.mca"
    if not path.exists() or path.stat().st_size == 0:
        return None
    return read_chunk(world, x, z, kind)


def validate(chunk, kind, x, z):
    if chunk["DataVersion"] != 3955:
        raise ValueError("Unexpected chunk version")
    if kind == "region":
        if (chunk["xPos"], chunk["zPos"]) != (x,z) or chunk["Status"] != "minecraft:full":
            raise ValueError("Unexpected terrain record")
    elif kind == "entities":
        if tuple(chunk["Position"]) != (x,z):
            raise ValueError("Unexpected entity position")
    else:
        for section in chunk["Sections"].values():
            for point in section.get("Records", []):
                px, _, pz = point["pos"]
                if (int(px)//16, int(pz)//16) != (x,z):
                    raise ValueError("Unexpected POI position")


def region_names(slot):
    for z in (31, 32):
        for x in (31, 32):
            if owner(x*32, z*32) == slot:
                for kind in KINDS:
                    yield f"{kind}/r.{x}.{z}.mca"


def validate_targets(world, slot):
    for x,z in TARGETS:
        if owner(x,z) != slot:
            continue
        for kind in KINDS:
            chunk = record(world, kind, x, z)
            if chunk is None:
                if kind == "region":
                    raise ValueError("Missing assigned chunk")
                continue
            validate(chunk, kind, x, z)


def validate_sectors(data):
    if len(data) < 8192 or len(data) % 4096:
        raise ValueError("Incomplete Anvil file")
    used = {0, 1}
    for i in range(0,4096,4):
        entry = int.from_bytes(data[i:i+4], "big")
        if not entry:
            continue
        start, length = entry >> 8, entry & 255
        sectors = range(start, start+length)
        if not length or (start+length)*4096 > len(data) or not used.isdisjoint(sectors):
            raise ValueError("Invalid sector allocation")
        used.update(sectors)
        pos = start*4096
        size = int.from_bytes(data[pos:pos+4], "big")
        if data[pos+4] != 2 or not 1 < size <= length*4096-4:
            raise ValueError("Unsupported or incomplete record")


def export(world, slot, bundle):
    validate_targets(world, slot)
    metadata = dict(slot=slot, settings=settings(world), files={})
    with zipfile.ZipFile(bundle, "x") as archive:
        for name in region_names(slot):
            path = world / name
            if not path.exists() or not path.stat().st_size:
                if name.startswith("region/"):
                    raise ValueError("Missing terrain region")
                continue
            data = path.read_bytes()
            validate_sectors(data)
            metadata["files"][name] = hashlib.sha256(data).hexdigest()
            archive.writestr(name, data)
        archive.writestr("manifest.json", json.dumps(metadata))
    print(digest(bundle), bundle)


def merge(base, output, bundles):
    if output.exists() or output.is_symlink() or output.resolve().is_relative_to(base.resolve()):
        raise ValueError("Use a new output outside the base world")
    if len(bundles) != 3:
        raise ValueError("Three bundles required")
    for kind in KINDS:
        for rx in (31, 32):
            for rz in (31, 32):
                if (base / kind / f"r.{rx}.{rz}.mca").exists():
                    raise ValueError("Destination region already exists")
    verify(base, True)
    config = settings(base)
    with tempfile.TemporaryDirectory(dir=output.parent) as folder:
        world = Path(folder) / "assembled"
        shutil.copytree(base, world, ignore=shutil.ignore_patterns("session.lock"))
        for slot, (file, expected) in enumerate(bundles):
            path = Path(file)
            if digest(path) != expected:
                raise ValueError("Transfer checksum mismatch")
            with zipfile.ZipFile(path) as archive:
                meta = json.loads(archive.read("manifest.json"))
                if meta["slot"] != slot or meta["settings"] != config:
                    raise ValueError("Wrong worker or world settings")
                names = set(meta["files"])
                if sorted(archive.namelist()) != sorted([*names, "manifest.json"]):
                    raise ValueError("Missing, duplicate or unlisted entry")
                for name in region_names(slot):
                    if name not in names and not name.startswith("region/"):
                        continue
                    names.remove(name)
                    data = archive.read(name)
                    if hashlib.sha256(data).hexdigest() != meta["files"][name]:
                        raise ValueError("Region checksum mismatch")
                    validate_sectors(data)
                    target = world / name
                    target.parent.mkdir(exist_ok=True)
                    with target.open("xb") as dest:
                        dest.write(data)
                validate_targets(world, slot)
                if names:
                    raise ValueError("Unassigned records")
        verify(world, False)
        world.rename(output)


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    sub = cli.add_subparsers(required=True)
    pack = sub.add_parser("export")
    pack.add_argument("world", type=Path)
    pack.add_argument("slot", type=int, choices=range(3))
    pack.add_argument("bundle", type=Path)
    join = sub.add_parser("merge")
    join.add_argument("base", type=Path)
    join.add_argument("output", type=Path)
    join.add_argument("pairs", nargs=6)
    args = cli.parse_args()
    if hasattr(args, "slot"):
        export(args.world, args.slot, args.bundle)
    else:
        merge(args.base, args.output, list(zip(args.pairs[::2], args.pairs[1::2])))
