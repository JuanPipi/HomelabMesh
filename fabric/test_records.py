"""Synthetic auxiliary record checks, independent of Minecraft."""
from pathlib import Path
import tempfile
import io

import nbtlib
from assemble import record, validate

def write_chunk(world, kind, x, z, data):
    import zlib
    path = world / kind / f"r.{x//32}.{z//32}.mca"
    path.parent.mkdir(exist_ok=True)
    if not path.exists():
        path.write_bytes(bytes(8192))
    payload = b"\x02" + zlib.compress(data)
    block = len(payload).to_bytes(4, "big") + payload
    block += bytes(-len(block) % 4096)
    with path.open("r+b") as f:
        sector = f.seek(0, 2) // 4096
        f.write(block)
        f.seek(4 * ((z % 32)*32 + x % 32))
        f.write(sector.to_bytes(3, "big") + bytes([len(block)//4096]))


fixtures = {
    "entities": '{DataVersion:3955,Position:[I;1022,1022],Entities:[{id:"minecraft:pig"}]}',
    "poi": '{DataVersion:3955,Sections:{"3":{Records:[{pos:[I;16352,55,16352],type:"minecraft:home"}]}}}',
}
with tempfile.TemporaryDirectory() as folder:
    world = Path(folder)
    for kind, value in fixtures.items():
        expected = nbtlib.File(nbtlib.parse_nbt(value))
        stream = io.BytesIO()
        expected.write(stream)
        write_chunk(world, kind, 1022, 1022, stream.getvalue())
        actual = record(world, kind, 1022, 1022)
        validate(actual, kind, 1022, 1022)
        if actual != expected:
            raise AssertionError(kind)
        try:
            validate(actual, kind, 1023, 1022)
        except ValueError:
            print(kind, "round trip and invalid coordinate checks passed")
        else:
            raise AssertionError("Accepted wrong position")
