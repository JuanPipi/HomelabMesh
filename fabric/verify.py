"""Read-only phase D check for a stopped Minecraft 1.21.1 test world."""
import argparse
import hashlib
import io
from pathlib import Path
import zlib

import nbtlib


def read_chunk(world, x, z, kind="region"):
    path = world / kind / f"r.{x // 32}.{z // 32}.mca"
    if not path.exists():
        return None
    with path.open("rb") as region:
        region.seek(4 * ((z % 32) * 32 + x % 32))
        entry = region.read(4)
        if len(entry) != 4:
            raise ValueError(f"Truncated header in {path}")
        if entry == bytes(4):
            return None
        region.seek(int.from_bytes(entry[:3], "big") * 4096)
        size = int.from_bytes(region.read(4), "big")
        if not 1 < size <= entry[3] * 4096 - 4 or region.read(1) != b"\x02":
            raise ValueError(f"Invalid size or unsupported compression at {x},{z}")
        return nbtlib.File.parse(io.BytesIO(zlib.decompress(region.read(size - 1))))


def verify(world, before):
    digest = hashlib.sha256()
    for z in range(1022, 1026):
        for x in range(1022, 1026):
            chunk = read_chunk(world, x, z)
            if before:
                if chunk is not None:
                    raise ValueError(f"Already present at {x},{z}")
                continue
            if chunk is None or (chunk["xPos"], chunk["zPos"]) != (x, z):
                raise ValueError(f"Missing or misplaced chunk at {x},{z}")
            if chunk["Status"] != "minecraft:full" or chunk["DataVersion"] != 3955:
                raise ValueError(f"Unexpected status or data version at {x},{z}")
            sections = [s for s in chunk["sections"] if "block_states" in s]
            if not sections or not any("data" in s["block_states"] for s in sections):
                raise ValueError(f"Missing terrain at {x},{z}")
            for section in sorted(sections, key=lambda s: int(s["Y"])):
                digest.update(f'{x},{z},{section["Y"]}:'.encode())
                section["block_states"].write(digest_stream := io.BytesIO())
                digest.update(digest_stream.getvalue())
    print("16 absent" if before else "16 full, block states SHA256 " + digest.hexdigest())


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("world", type=Path)
    parser.add_argument("--before", action="store_true")
    args = parser.parse_args()
    if not (args.world / "level.dat").is_file():
        parser.error("Expected an existing world directory")
    verify(args.world, args.before)
