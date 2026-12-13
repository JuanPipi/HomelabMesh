"""Offline, single-host test of region ownership with a cooperative journal."""
import argparse
from contextlib import contextmanager
import fcntl
import hashlib
import json
from pathlib import Path
import shutil
import tempfile
import nbtlib


@contextmanager
def stopped(world):
    # Minecraft Java FileChannel uses POSIX record locks on this Linux host.
    with (world / "session.lock").open("a+b") as lock:
        fcntl.lockf(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        yield


def digest(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def move(journal, old, base, new, epoch, rx, rz):
    old, base, new = old.resolve(), base.resolve(), new.absolute()
    if old == base or new.exists() or new.is_symlink() or any(new.resolve().is_relative_to(p) for p in (old,base)):
        raise ValueError("Need distinct stopped worlds and unused output")
    with journal.with_suffix(".lock").open("a+b") as guard:
        fcntl.flock(guard, fcntl.LOCK_EX)
        if journal.exists():
            state = json.loads(journal.read_text())
            if (state["owner"],state["epoch"],state["region"]) != (str(old),epoch,[rx,rz]):
                raise ValueError("Stale owner or generation")
        elif epoch != 0:
            raise ValueError("Missing journal")
        with stopped(old), stopped(base), tempfile.TemporaryDirectory(dir=new.parent) as tmp:
            a,b = [nbtlib.load(w / "level.dat")["Data"] for w in (old,base)]
            if a["DataVersion"] != 3955 or b["DataVersion"] != 3955 or a["WorldGenSettings"] != b["WorldGenSettings"]:
                raise ValueError("Different world configuration")
            out = Path(tmp)/"next"
            shutil.copytree(base,out,ignore=shutil.ignore_patterns("session.lock"))
            hashes = {}
            for kind in ("region","entities","poi"):
                rel = Path(kind)/f"r.{rx}.{rz}.mca"
                if (out/rel).exists():
                    raise ValueError("Occupied destination region")
                if not (old/rel).exists():
                    if kind=="region":
                        raise ValueError("Missing terrain")
                    continue
                (out/kind).mkdir(exist_ok=True)
                shutil.copyfile(old/rel,out/rel)
                hashes[kind] = digest(out/rel)
                if hashes[kind] != digest(old/rel):
                    raise IOError("Copy mismatch")
            state = dict(owner=str(new.resolve()),epoch=epoch+1,region=[rx,rz],hashes=hashes)
            out.rename(new)
            # A crash before journal publication leaves a non-authoritative copy.
            with tempfile.NamedTemporaryFile(dir=journal.parent,mode="w",delete=False) as f:
                json.dump(state,f)
            Path(f.name).replace(journal)
            return state


if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    for key in ("journal","old","base","new"):
        cli.add_argument(key,type=Path)
    for key in ("epoch","rx","rz"):
        cli.add_argument(key,type=int)
    print(move(**vars(cli.parse_args())))
