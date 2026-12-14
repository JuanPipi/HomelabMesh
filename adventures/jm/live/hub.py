"""Loopback sidecar for disposable Fabric worlds. Stages NBT, never edits live regions."""
import argparse
import asyncio
import base64
import gzip
import hashlib
import hmac
import io
import json
import os
from pathlib import Path
import re
import time
import uuid
import nbtlib
from publish import publish


def log(event, **fields):
    print(json.dumps(dict(event=event, **fields)), flush=True)


def region(point):
    return tuple(v // 32 for v in point)


class Hub:
    def __init__(self, folder, seed, limit, follow=False):
        self.folder = folder
        self.seed = str(seed)
        self.limit = limit
        self.follow = follow
        self.queue = {}
        self.done = set()
        self.nodes = {}
        self.leases = {}
        self.owner = {}
        self.sequence = 0
        self.groups = set()
        self.attempted = set()
        self.previous = {}
        self.allowed = None
        self.playing = set()
        self.counts = {}
        self.lanes = {}
        self.cpu = {}
        self.started = {}
        self.spans = []
        self.speed = {}
        self.parallel = False

    def group(self, point):
        x,z = point
        batch = {(x+i,z+j) for i in range(-2,3) for j in range(-2,3)}
        if max(abs(x),abs(z)) > 1874997:
            return
        if len(batch | self.done | set(self.queue) | {p for _,p,_ in self.leases.values()}) > self.limit:
            return
        self.groups.add(point)
        for p in sorted(batch):
            self.add(p)
            if self.parallel and p in self.queue:
                self.lanes.setdefault(p,point)

    def ready(self):
        for x,z in self.groups - self.attempted:
            if all((x+i,z+j) in self.done for i in range(-2,3) for j in range(-2,3)):
                self.attempted.add((x,z))
                yield x,z

    def add(self, point):
        if len(point) != 2 or any(type(i) is not int or abs(i) > 1874999 for i in point):
            raise ValueError("outside world")
        if point in self.done or point in self.queue or any(p == point for _,p,_ in self.leases.values()):
            return
        if len(self.done) + len(self.queue) + len(self.leases) < self.limit:
            self.queue[point] = 0

    def report(self, name, metrics, now):
        if metrics["seed"] != self.seed:
            raise ValueError("seed mismatch")
        tps, mspt, heap = (float(metrics[k]) for k in ("tps", "mspt", "heap"))
        if not (0 <= tps <= 20 and 0 <= mspt <= 60000 and 0 <= heap <= 1):
            raise ValueError("invalid metrics")
        self.nodes[name] = (now, tps, mspt, heap)
        if metrics["players"]:
            self.playing.add(name)
        else:
            self.playing.discard(name)
        if self.follow:
            current = {tuple(p) for p in metrics["players"][:10]}
            previous = self.previous.get(name,set())
            for x,z in sorted(current - previous):
                if previous:
                    a,b = min(previous,key=lambda p: (p[0]-x)**2+(p[1]-z)**2)
                    dx,dz = x-a,z-b
                    if 0 < max(abs(dx),abs(dz)) <= 8:
                        length = max(abs(dx),abs(dz))
                        distances = (12,18,24) if self.parallel else (12,)
                        for d in distances:
                            if self.parallel and len(self.queue)+len(self.leases) >= 60:
                                break
                            self.group((x+round(d*dx/length),z+round(d*dz/length)))
            self.previous[name] = current

    def cancel(self, name):
        if name in self.leases:
            attempt, point, _ = self.leases.pop(name)
            self.queue = {point: attempt, **self.queue}
            log("requeue", node=name, point=point, attempt=attempt)
        self.started.pop(name,None)
        self.nodes.pop(name, None)
        self.previous.pop(name, None)
        self.playing.discard(name)

    def assign(self, name, now):
        for key, (_,_,deadline) in list(self.leases.items()):
            if now >= deadline:
                self.cancel(key)
        if name in self.leases or not self.queue:
            return {}
        # In F9 lanes represent independent job groups in private worlds.
        # Raw point commands still serialize by region.
        busy = {self.lanes.get(p,region(p)) for _,p,_ in self.leases.values()}
        eligible = {}
        for key,(stamp,tps,mspt,heap) in self.nodes.items():
            if self.allowed is not None and key not in self.allowed:
                continue
            playing = key in self.playing
            if (key not in self.leases and now-stamp < 2 and heap < .89
                    and tps >= (19 if playing else 15) and mspt < (32 if playing else 48)):
                eligible[key] = mspt + (20-tps)*4 + heap*10 + (20 if playing else 0)
        if name not in eligible:
            return {}
        if self.parallel:
            # Match whole warm lanes first. A busy owner keeps its lane;
            # a disconnected or overloaded owner can be replaced.
            candidates = {}
            for p in self.queue:
                key = self.lanes.get(p,region(p))
                if key not in busy:
                    candidates.setdefault(key,p)
            pairs = {}
            for key,p in candidates.items():
                old = self.owner.get(key)
                if old in eligible and old not in pairs:
                    pairs[old] = p
            for key,p in candidates.items():
                if p in pairs.values():
                    continue
                free = [k for k in eligible if k not in pairs]
                if not free:
                    break
                chosen = min(free,key=lambda k:(eligible[k]+min(20, self.speed.get(k,0)*2),k))
                pairs[chosen] = p
            points = [pairs[name]] if name in pairs else []
        else:
            points = self.queue
        for point in points:
            r = self.lanes.get(point,region(point))
            if r in busy:
                continue
            old = self.owner.get(r)
            if not self.parallel and min(eligible,key=lambda k:eligible[k]-(6 if k==old else 0)) != name:
                continue
            self.started[name] = now
            self.sequence += 1
            self.leases[name] = (self.sequence, point, now+55)
            self.owner[r] = name
            del self.queue[point]
            log("lease", node=name, point=point, previous=old, attempt=self.sequence)
            return dict(id=self.sequence,x=point[0],z=point[1])
        return {}

    def accept(self, name, attempt, encoded, now):
        current = self.leases.get(name)
        if not current or current[0] != attempt or now >= current[2]:
            raise ValueError("stale result")
        point = current[1]
        data = base64.b64decode(encoded, validate=True)
        with gzip.GzipFile(fileobj=io.BytesIO(data)) as stream:
            raw = stream.read(8388609)
        if len(raw) > 8388608:
            raise ValueError("oversize")
        tag = nbtlib.File.parse(io.BytesIO(raw))
        if (tag["xPos"],tag["zPos"]) != point or tag["Status"] != "minecraft:full" or tag["DataVersion"] != 3955 or not tag["sections"]:
            raise ValueError("invalid terrain")
        path = self.folder / f"{point[0]}.{point[1]}.nbt.gz"
        tmp = path.with_suffix(".tmp")
        tmp.write_bytes(data)
        tmp.replace(path)
        end = time.monotonic()
        start = self.started.pop(name)
        self.spans.append((start,end,name))
        self.speed[name] = .75*self.speed.get(name,end-start)+.25*(end-start)
        self.done.add(point)
        self.counts[name] = self.counts.get(name,0) + 1
        del self.leases[name]
        log("staged", node=name, point=point, size=len(data), sha256=hashlib.sha256(data).hexdigest(),
            block_entities=len(tag.get("block_entities", [])), total=len(self.done))


def overlap(spans):
    events = sorted((t,step) for a,b,_ in spans for t,step in [(a,1),(b,-1)])
    durations = [0.0]*4
    active = 0
    last = 0
    for t,step in events:
        if active:
            durations[active] += t-last
        active += step
        last = t
    return [round(v,3) for v in durations[1:]]


async def compare(hub, solo=False):
    """Same 27 targets in every fresh run, including solo reference runs."""
    nodes = ("phytri","atlas","nexus")
    participants = nodes[:1] if solo else nodes
    follow = hub.follow
    hub.follow = False
    try:
        async with asyncio.timeout(900):
            while True:
                if hub.playing:
                    return
                now=time.monotonic()
                if all(k in hub.nodes and now-hub.nodes[k][0]<1 and
                       hub.nodes[k][1]>=15 and hub.nodes[k][2]<48 and hub.nodes[k][3]<.89
                       for k in participants):
                    break
                await asyncio.sleep(.15)
            hub.allowed=set(participants)
            for i in range(3):
                for x in range(3):
                    for z in range(3):
                        hub.add((2512+i*32+x,2576+z))
            targets=set(hub.queue)
            start=time.monotonic()
            cpu=hub.cpu.copy()
            log("trial",workers=len(participants),chunks=len(targets))
            async with asyncio.timeout(360):
                while not targets.issubset(hub.done):
                    if hub.playing:
                        return
                    await asyncio.sleep(.05)
            elapsed=time.monotonic()-start
            cores={k:round((hub.cpu[k]-cpu[k])/1e9/elapsed,2) for k in participants
                   if k in cpu and k in hub.cpu and hub.cpu[k]>=cpu[k]}
            log("result",workers=len(participants),seconds=round(elapsed,2),
                chunks_per_s=round(len(targets)/elapsed,3),avg_jvm_cores=cores,
                concurrent_seconds_1_2_3=overlap(hub.spans),
                counts={k:hub.counts.get(k,0) for k in nodes})
            log("comparison_complete")
    except TimeoutError:
        log("comparison_timeout")
    finally:
        hub.allowed = None
        hub.follow = follow
        log("play_mode")


async def main(args):
    token = os.environ["MESH_TOKEN"]
    if not re.fullmatch("[0-9a-f]{64}",token) or not 1 <= args.limit <= 4096:
        raise ValueError("Expected 64 hex characters and a limit of 1..4096")
    folder = args.output / uuid.uuid4().hex
    folder.mkdir(parents=True)
    (folder / "seed").write_text(str(args.seed))
    hub = Hub(folder,args.seed,args.limit,args.follow)
    hub.parallel = True
    active = set()
    async def publisher():
        while True:
            for x,z in list(hub.ready()):
                target = folder / f"group-{x}-{z}"
                try:
                    await asyncio.to_thread(publish,folder,target,x,z)
                    log("published",folder=str(target))
                except (ValueError,KeyError,OSError) as exc:
                    log("excluded",point=[x,z],reason=str(exc))
            await asyncio.sleep(.25)

    async def session(reader, writer):
        name = None
        last = 0
        try:
            while line := await asyncio.wait_for(reader.readline(), 60):
                packet = json.loads(line)
                if packet.get("probe") and hmac.compare_digest(packet["token"],token):
                    writer.write(b"end\n" if Path("end").exists() else b"running\n")
                    await writer.drain()
                    return
                node = packet["node"]
                if not hmac.compare_digest(packet["token"], token) or not re.fullmatch("[A-Za-z0-9_-]{1,32}",node):
                    return
                if name is None:
                    if node in active or len(active) >= 3:
                        return
                    name = node
                    active.add(name)
                if name != node:
                    return
                now = time.monotonic()
                hub.report(name,packet["metrics"],now)
                if type(packet.get("cpuNs")) is int and packet["cpuNs"]>=0:
                    hub.cpu[name]=packet["cpuNs"]
                if now-last >= 5:
                    log("metrics",node=name,tps=hub.nodes[name][1],mspt=hub.nodes[name][2],heap=hub.nodes[name][3],cores=packet["metrics"].get("cores",0))
                    last = now
                if "id" in packet:
                    hub.accept(name, packet["id"],packet["nbt"],now)
                writer.write(json.dumps(hub.assign(name,time.monotonic())).encode()+b"\n")
                await writer.drain()
        except Exception as error:
            log("rejected",node=name,reason=type(error).__name__)
        finally:
            if name:
                active.remove(name)
                hub.cancel(name)
            writer.close()

    async def commands():
        while True:
            try:
                line = await asyncio.to_thread(input)
            except EOFError:
                return
            try:
                if line.startswith("group "):
                    hub.group(tuple(map(int,line.split()[1:])))
                else:
                    hub.add(tuple(map(int,line.split())))
            except ValueError:
                log("invalid_command")

    server = await asyncio.start_server(session,"127.0.0.1",args.port,limit=4*1024*1024)
    log("ready",folder=str(folder))
    async with server:
        tasks = [publisher(),server.serve_forever()]
        if args.compare:
            tasks.append(compare(hub,args.solo))
        else:
            tasks.append(commands())
        await asyncio.gather(*tasks)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--seed",type=int,required=True)
    parser.add_argument("--port",type=int,default=29555)
    parser.add_argument("--output",type=Path,required=True)
    parser.add_argument("--limit",type=int,default=64)
    parser.add_argument("--follow",action="store_true")
    parser.add_argument("--compare",action="store_true")
    parser.add_argument("--solo",action="store_true")
    args = parser.parse_args()
    if args.compare and args.limit < 27:
        parser.error("Comparison requires at least 27 slots")
    asyncio.run(main(args))
