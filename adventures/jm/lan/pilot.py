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
    return {"server-ip":"127.0.0.1","server-port":0,"white-list":"true","enforce-whitelist":"true",
            "level-seed":"20261213","level-name":"world","difficulty":"hard","simulation-distance":4,
            "view-distance":8,"online-mode":"true","enable-rcon":"false","enable-query":"false"}

def g1empty():
    import runpy
    path=Path.home()/"homelab-adventures-g"
    if not (path/"ready").is_file():return False
    ip=next(x.split("=",1)[1] for x in (path/"server.properties").read_text().splitlines() if x.startswith("server-ip="))
    return runpy.run_path("/usr/local/sbin/homelab-game-mode.py")["players"](ip)==0

def finished(token):
    try:
        with socket.create_connection(("127.0.0.1",29555),2) as conn:
            conn.sendall(json.dumps(dict(token=token,probe=True)).encode()+b"\n")
            return conn.makefile("rb").readline()==b"end\n"
    except OSError:return False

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


from pathlib import Path
import json, zipfile
def fix(root):
    dest=root/'world/datapacks/homelab-compat'
    dest.mkdir(parents=True,exist_ok=True)
    (dest/'pack.mcmeta').write_text(json.dumps({'pack':{'pack_format':48,'description':'Homelab Adventures 1.21.1'}}))
    for name,ns in [('when-dungeons-arise','dungeons_arise'),('toms-storage','toms_storage')]:
        with zipfile.ZipFile(root/'mods'/(name+'.jar')) as z:
            for f in z.namelist():
                if not f.startswith('data/'+ns+'/advancement/') or not f.endswith('.json') or '..' in f:continue
                d=json.loads(z.read(f))
                icon=d.get('display',{}).get('icon',{})
                orphan=d.get('parent')=='dungeons_arise:find_small_prairie_house'
                if orphan:d['parent']='dungeons_arise:wda_root'
                if 'item' in icon:icon['id']=icon.pop('item')
                elif f.endswith('/unlock_redstone.json'):
                    d['criteria']['inv_changed-redstone']['conditions']['items'][0]['items']='minecraft:redstone'
                elif not orphan:continue
                (dest/f).parent.mkdir(parents=True,exist_ok=True)
                (dest/f).write_text(json.dumps(d))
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
    if main and not g1empty():raise SystemExit("G1 busy or unavailable")
    if main:
        free_port("127.0.0.1",29555)
    boost=False
    ram=available()
    heap={"phytri":2304,"atlas":2048,"nexus":1500}[node]
    if ram<heap+1000:raise SystemExit("Insufficient free memory for isolated K")
    if shutil.disk_usage(root).free<4*1024**3:
        raise SystemExit("Need 4 GiB disk")
    work=root/cfg["run"]
    work.mkdir()
    print(f"{node}: {work} | {ram} MiB free | Xmx={heap}M",flush=True)
    cache=root/"assets-k"
    cache.mkdir(exist_ok=True)
    java=runtime(cache,pins)
    (work/"mods").mkdir()
    for name in pins:
        if name.endswith(".jar"):
            src=fetch(cache,name,pins)
            shutil.copyfile(src,work/name)
    fix(work)
    (work/"fabric-server-launcher.properties").write_text("serverJar=server.jar\n")
    if main:
        if not g1empty():raise SystemExit("Player joined")
        for package in ["numpy.whl","nbtlib.whl"]:
            with zipfile.ZipFile(fetch(cache,package,pins)) as whl:
                whl.extractall(work/"deps")
        for name in ("hub.py","publish.py"):
            (work/name).write_text(sources[name])
    (work/"server.properties").write_text("".join(f"{k}={v}\n" for k,v in properties(cfg).items()))
    allowed=[]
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
                          "--limit","27"] + (["--compare"] if cfg.get("compare") else []) + (["--solo"] if cfg.get("solo") else []),cwd=work,stdin=sp.DEVNULL,stdout=sp.PIPE,
                         env=dict(env,PYTHONPATH=str(work/"deps")),text=True)
            ready=json.loads(hub.stdout.readline())
            folder=work/ready["folder"]

            def telemetry():
                with (work/"metrics.jsonl").open("w") as out:
                    for line in hub.stdout:
                        out.write(line)
                        out.flush()
                        r=json.loads(line)
                        if r["event"] in ("comparison_complete","comparison_timeout"):
                            (work/"end").touch()
                        if r["event"]=="metrics":
                            print(f'{r["node"]}: TPS={r["tps"]:.1f} MSPT={r["mspt"]:.2f} heap={r["heap"]:.0%} JVMcores={r["cores"]:.2f}',flush=True)
                        elif r["event"] in ("published","excluded","requeue","trial","result","comparison_complete","comparison_timeout","play_mode"):
                            print(line.strip(),flush=True)
            threading.Thread(target=telemetry,daemon=True).start()
        prefix=[]
        game=sp.Popen(prefix+[java,"-Xms256M","-XX:+UseSerialGC",f"-Xmx{heap}M","-XX:ActiveProcessorCount=2","-cp","*",
                       "net.fabricmc.loader.impl.launch.server.FabricServerLauncher","nogui"],
                      cwd=work,stdin=sp.PIPE,stdout=sp.PIPE,stderr=sp.STDOUT,env=env,text=True)
        def console():
            with (work/"launch.log").open("w") as log:
                for line in game.stdout:
                    log.write(line)
                    log.flush()
                    if "Done (" in line:
                        print("READY "+node+" (isolated)",flush=True)
                    elif any(k in line for k in ("ERROR","WARN","[Mesh]","Exception","Starting minecraft")):
                        print(line.strip(),flush=True)
        threading.Thread(target=console,daemon=True).start()
        deadline=time.monotonic()+1800
        while not stopping.wait(2):
            if main:
                if (work/"end").exists() or not g1empty():
                    (work/"end").touch()
                    time.sleep(8)
                    break
            elif finished(cfg["token"]):
                break
            if os.getppid()!=parent or (work/"STOP").exists() or time.monotonic()>deadline:
                break
            if game.poll() is not None or (hub and hub.poll() is not None):
                raise RuntimeError("Process exited; inspect launch.log")
    finally:
        stop_process(game,True)
        stop_process(hub)
        print("Stopped "+node,flush=True)
