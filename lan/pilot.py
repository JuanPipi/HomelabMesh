"""Single-session LAN pilot for an unprivileged Ubuntu account. Launched by pilot.ps1."""
import fcntl
import hashlib
import ipaddress
import json
import os
from pathlib import Path
import platform
import re
import shutil
import signal
import socket
import subprocess as sp
import sys
import tarfile
import threading
import time
import uuid
import zipfile


def fetch(folder, name, pins):
    url, expected = pins[name]
    path = folder/name
    path.parent.mkdir(exist_ok=True)
    if not path.exists():
        part = path.with_suffix(".partial")
        sp.run(["curl","--proto","=https","--proto-redir","=https","-fsSL","--retry","2",
                "--max-time","240",url,"-o",str(part)], check=True)
    else:
        part = path
    with part.open("rb") as stream:
        if hashlib.file_digest(stream,"sha256").hexdigest() != expected:
            raise ValueError("Invalid SHA256: " + name)
    if part != path:
        part.replace(path)
    return path


def runtime(root,pins):
    java = shutil.which("java")
    if java and re.search(r'version "21[."]',sp.getoutput("java -version")):
        return java
    archive = fetch(root,"runtime.tar.gz",pins)
    target = root / "runtime"
    target.mkdir(exist_ok=True)
    with tarfile.open(archive) as jar:
        jar.extractall(target,filter="data")
    return str(next(target.glob("*/bin/java")))


def free_port(ip,port):
    with socket.socket() as s:
        s.setsockopt(socket.SOL_SOCKET,socket.SO_REUSEADDR,1)
        s.bind((ip,port))
        s.listen(1)


def properties(cfg):
    main = cfg["node"]=="phytri"
    return dict(zip(("server-ip","server-port"),(cfg["ip"],25665) if main else ("127.0.0.1",0))) | {
        "motd":"HomelabMesh F9 "+cfg["run"],"online-mode":"true","white-list":"true",
        "enforce-whitelist":"true","enable-rcon":"false","enable-query":"false",
        "gamemode":"creative","difficulty":"normal","pvp":"false","max-players":1,
        "view-distance":6,"simulation-distance":4,"level-seed":20261213,
        "spawn-protection":0,"level-name":"pilot","enable-command-block":"false"}


def stop_process(p, game=False):
    if p is None or p.poll() is not None:
        return
    if game:
        try:
            p.stdin.write("save-all flush\nstop\n")
            p.stdin.flush()
            p.wait(timeout=60)
            return
        except (BrokenPipeError,sp.TimeoutExpired):
            pass
    p.terminate()
    p.wait(timeout=60)


def memory_plan(node, ram, boost):
    baseline={"phytri":4096,"atlas":2304,"nexus":1400}[node]
    if ram < baseline+900:
        raise SystemExit(f"Need at least {baseline+900} MiB available")
    if not boost:
        return baseline
    # Allow for native JVM, thread stacks, buffers and the primary's Python hub.
    native={"phytri":1536,"atlas":1024,"nexus":768}[node]
    budget=min(ram*95//100-native,ram-900)
    heap=(budget//64)*64
    if heap<baseline:
        raise SystemExit("Not enough headroom for Boost95")
    return heap


def cpu_scope():
    # Relative priority inside the user manager only. Keep the full CPU burst.
    prefix=["systemd-run","--user","--scope","--quiet","--property=CPUWeight=1900","--"]
    try:
        sp.run(prefix+["/usr/bin/true"],check=True,timeout=8)
    except (OSError,sp.SubprocessError):
        print("CPUWeight unavailable, using normal scheduling",flush=True)
        return []
    return prefix


def available():
    return int(re.search(r"MemAvailable:\s+(\d+)",Path("/proc/meminfo").read_text())[1])//1024


def wait_lock(guard, seconds=120):
    deadline=time.monotonic()+seconds
    announced=False
    while True:
        try:
            fcntl.flock(guard,fcntl.LOCK_EX|fcntl.LOCK_NB)
            return
        except BlockingIOError:
            if not announced:
                print("Waiting for previous pilot to save and exit...",flush=True)
                announced=True
            if time.monotonic()>=deadline:
                raise SystemExit("Pilot still active. Check previous SSH windows and STOP the intended run. Keep pilot.lock.")
            time.sleep(0.5)


def stop_runs(ids):
    root=Path.home()/".homelabmesh-f8"
    if not ids or not all(re.fullmatch("[0-9a-f]{16}",i) for i in ids):
        raise SystemExit("Invalid run ID")
    if not root.exists():
        return
    if root.is_symlink():
        raise SystemExit("Unexpected pilot directory")
    for i in ids:
        folder=root/i
        if folder.is_dir() and not folder.is_symlink():
            try:
                (folder/"STOP").touch(exist_ok=False)
            except FileExistsError:
                if not (folder/"STOP").is_file():
                    raise
            print("STOP requested: "+i,flush=True)
    with (root/"pilot.lock").open("a") as guard:
        wait_lock(guard)
        print("Pilot lock free",flush=True)


def run(cfg,pins,sources):
    os.umask(0o077)
    node = cfg["node"]
    main = node=="phytri"
    if cfg["eula"] is not True or os.geteuid()==0 or platform.machine()!="x86_64":
        raise SystemExit("Requires EULA acceptance and a non-root x86-64 account")
    if sys.version_info<(3,12) or (main and sys.version_info[:2]!=(3,12)):
        raise SystemExit("Need Python 3.12 on primary and >=3.12 on workers")
    if not ipaddress.IPv4Address(cfg["ip"]).is_private:
        raise ValueError("Expected LAN IP")
    if not re.fullmatch("[a-f0-9]{64}",cfg["token"]) or not re.fullmatch("[a-zA-Z0-9_]{1,16}",cfg["player"]):
        raise ValueError("Invalid player or session key")
    if not re.fullmatch("[a-f0-9]{16}",cfg["run"]):
        raise ValueError("Invalid run ID")
    root=Path.home()/".homelabmesh-f8"
    root.mkdir(exist_ok=True)
    guard=(root/"pilot.lock").open("a")
    wait_lock(guard)
    free_port(cfg["ip"],25665 if main else 0)
    if main:
        free_port("127.0.0.1",29555)
    boost=cfg.get("boost95") is True
    ram=available()
    heap=memory_plan(node,ram,boost)
    if shutil.disk_usage(root).free<4*1024**3:
        raise SystemExit("Need 4 GiB disk")
    work=root/cfg["run"]
    work.mkdir()
    print(f"{node}: {work} | {ram} MiB free | Xmx={heap}M",flush=True)
    cache=root/"assets"
    cache.mkdir(exist_ok=True)
    java=runtime(cache,pins)
    (work/"mods").mkdir()
    for name in pins:
        if name.endswith(".jar"):
            src=fetch(cache,name,pins)
            shutil.copyfile(src,work/name)
    if main:
        for package in ["numpy.whl","nbtlib.whl"]:
            with zipfile.ZipFile(fetch(cache,package,pins)) as whl:
                whl.extractall(work/"deps")
        for name in ("hub.py","publish.py"):
            (work/name).write_text(sources[name])
    (work/"server.properties").write_text("".join(f"{k}={v}\n" for k,v in properties(cfg).items()))
    allowed=[{"name":cfg["player"],"uuid":str(uuid.UUID(cfg["uuid"]))}] if main else []
    (work/"whitelist.json").write_text(json.dumps(allowed))
    (work/"eula.txt").write_text("eula=true\n")
    env=dict(os.environ,MESH_TOKEN=cfg["token"],MESH_NODE=node,MESH_PORT="29555",MESH_LIVE="DISPOSABLE_WORLD")
    for k in ["MESH_PILOT","MESH_CACHE","MESH_IMPORT"]:
        env.pop(k,None)
    stopping=threading.Event()
    parent=os.getppid()
    for sig in (signal.SIGHUP,signal.SIGTERM,signal.SIGINT):
        signal.signal(sig,lambda *_:stopping.set())
    hub=game=None
    try:
        if main:
            hub=sp.Popen([sys.executable,"-u","hub.py","--seed","20261213","--output","cache",
                          "--limit","256","--follow"] + (["--compare"] if cfg.get("compare") else []) + (["--solo"] if cfg.get("solo") else []),cwd=work,stdin=sp.DEVNULL,stdout=sp.PIPE,
                         env=dict(env,PYTHONPATH=str(work/"deps")),text=True)
            ready=json.loads(hub.stdout.readline())
            folder=work/ready["folder"]
            if cfg["import"]:
                env.update(MESH_IMPORT="DISPOSABLE_WORLD",MESH_CACHE=str(folder))
            def telemetry():
                with (work/"metrics.jsonl").open("w") as out:
                    for line in hub.stdout:
                        out.write(line)
                        out.flush()
                        r=json.loads(line)
                        if r["event"]=="metrics":
                            print(f'{r["node"]}: TPS={r["tps"]:.1f} MSPT={r["mspt"]:.2f} heap={r["heap"]:.0%} JVMcores={r["cores"]:.2f}',flush=True)
                        elif r["event"] in ("published","excluded","requeue","trial","result","comparison_complete","comparison_timeout","play_mode"):
                            print(line.strip(),flush=True)
            threading.Thread(target=telemetry,daemon=True).start()
        prefix=cpu_scope() if boost else []
        if boost:
            heap=min(heap,memory_plan(node,available(),True))
            print(f"Boost95 Xmx={heap}M CPUWeight={'1900 requested' if prefix else 'default'}",flush=True)
        game=sp.Popen(prefix+[java,"-Xms512M",f"-Xmx{heap}M","-XX:ActiveProcessorCount=2","-cp","*",
                       "net.fabricmc.loader.impl.launch.server.FabricServerLauncher","nogui"],
                      cwd=work,stdin=sp.PIPE,stdout=sp.PIPE,stderr=sp.STDOUT,env=env,text=True)
        def console():
            with (work/"launch.log").open("w") as log:
                for line in game.stdout:
                    log.write(line)
                    log.flush()
                    if "Done (" in line:
                        print("READY "+node+(" "+cfg["ip"]+":25665" if main else ""),flush=True)
                    elif any(k in line for k in ("ERROR","WARN","[Mesh]","Exception","Starting minecraft")):
                        print(line.strip(),flush=True)
        threading.Thread(target=console,daemon=True).start()
        deadline=time.monotonic()+7200
        while not stopping.wait(2):
            if os.getppid()!=parent or (work/"STOP").exists() or time.monotonic()>deadline:
                break
            if game.poll() is not None or (hub and hub.poll() is not None):
                raise RuntimeError("Process exited; inspect launch.log")
    finally:
        stop_process(game,True)
        stop_process(hub)
        print("Stopped "+node,flush=True)
