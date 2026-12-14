"""Managed progression, Overworld only. Run as the G1 service owner."""
import sys,os,time,subprocess as sp,signal,json,re,gzip,shutil,fcntl
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parent))
import base as b,terrain as t
STEPS=t.RADII[:-1]
STATE=Path('progress-j.json')
UNIT='adventures-progress.service'
def record(r,mode):
    data=dict(radius=r,mode=mode,utc=time.time())
    temp=STATE.with_suffix('.new')
    temp.write_text(json.dumps(data))
    temp.replace(STATE)
    print(data,flush=True)
def task():
    p=b.fields(b.TASK)
    r=float(p['radius'])
    if not (r in STEPS and p['world']=='minecraft:overworld' and p['shape']=='square'
            and float(p['center-x'])==float(p['center-z'])==0 and p['cancelled'] in ('true','false')):
        raise SystemExit('Unexpected selection. No action.')
    return int(r),p['cancelled']=='false'
def finished(line,r):
    return bool(re.match(r'^\[\d\d:\d\d:\d\d\] \[[^\]]+/INFO\]: \[Chunky\] ',line)) and f'[Chunky] Task finished for minecraft:overworld. Processed: {t.area(r)} chunks (100.00%)' in line
def plan():
    r,resume=task()
    if STATE.exists():
        state=json.loads(STATE.read_text())
        if state['mode']=='hold':raise SystemExit('Paused by operator')
    if resume:return r,'resume'
    if STATE.exists() and state['mode']=='done' and state['radius']==r:pass
    else:
        sources=[b.LOG]+sorted(Path('logs').glob('*.log.gz'),reverse=True)[:4]
        found=False
        for path in sources:
            with (gzip.open if path.suffix=='.gz' else open)(path,'rt',errors='replace') as log:
                if any(finished(line,r) for line in log):found=True; break
        if not found:raise SystemExit('No completion proof. Refusing a fresh start.')
    idx=STEPS.index(r)+1
    return (STEPS[idx],'start') if idx<len(STEPS) else (r,'done')
def start(r):
    if r not in STEPS[1:]:raise ValueError(r)
    command=f'chunky world minecraft:overworld\nchunky shape square\nchunky center 0 0\nchunky radius {r}\nchunky start\n'
    if not b.PIPE.is_fifo():raise RuntimeError('pipe unavailable')
    fd=os.open(b.PIPE,os.O_WRONLY|os.O_NONBLOCK|os.O_NOFOLLOW)
    try:os.write(fd,command.encode())
    finally:os.close(fd)
def idle(count):
    try:
        if not b.ready() or count()!=0 or shutil.disk_usage('.').free<25*t.G:return False
        lock=Path.home()/'.homelabmesh-f8/pilot.lock'
        if lock.exists():
            with lock.open('r') as f:fcntl.flock(f,fcntl.LOCK_SH|fcntl.LOCK_NB)
        return True
    except Exception:return False
def watch(count):
    empty=None; running=False; log=None; pending=0
    try:
        while True:
            time.sleep(3)
            if log:
                if not b.ready() or os.fstat(log.fileno()).st_ino!=b.LOG.stat().st_ino:
                    if running and b.ready():b.send('pause')
                    running=False;log.close();log=None;empty=None;continue
                for line in log:
                    if not re.match(r'^\[\d\d:\d\d:\d\d\] \[[^\]]+/INFO\]: \[Chunky\] ',line):continue
                    if finished(line,r):
                        running=False;record(r,'done');empty=None
                        if r==STEPS[-1]:return
                        break
                    if 'Task paused for minecraft:overworld.' in line and running:
                        running=False;record(r,'hold');return
                    if 'Task continuing for minecraft:overworld.' in line or 'Task started in minecraft:overworld' in line:
                        pending=0
                if not running:log.close();log=None
            if not idle(count):
                empty=None
                if running:
                    b.send('pause');running=False;record(r,'waiting')
                    log.close();log=None
                continue
            now=time.monotonic()
            if running:
                if pending and now-pending>60:record(r,'hold');return
                continue
            if empty is None:empty=now
            if now-empty<120:continue
            r,action=plan()
            if action=='done':return
            report=t.measure()
            print(json.dumps(report),flush=True)
            if r>512 and not report['projections'][r]['allowed']:
                print('Space or sample insufficient. Recheck after 30 minutes.')
                empty=now+1680;continue
            if not idle(count):empty=None;continue
            log=b.LOG.open(errors='replace');log.seek(0,2)
            running=True;pending=time.monotonic()
            if action=='resume':b.send('continue')
            else:start(r)
            record(r,'requested')
    finally:
        if running and b.ready():b.send('pause')
def system(*args):sp.run(['systemctl','--user',*args],check=True)
def install(count):
    if not b.ready():sys.exit('Wait for G1 to be ready')
    print('Online',count(),'Next',plan())
    unit=Path.home()/'.config/systemd/user'/UNIT
    if unit.exists():
        if unit.read_text()!=service:sys.exit('Different service already exists')
        system('enable','--now',UNIT)
        return
    old=unit.with_name(b.UNIT)
    if old.exists():
        if 'idle-chunky.py watch' not in old.read_text():sys.exit('Check previous service')
        system('disable','--now',b.UNIT)
    with unit.open('x') as f:f.write(service)
    system('daemon-reload')
    system('enable','--now',UNIT)
    system('is-active',UNIT)
service="""[Unit]
Description=Progressive Chunky Overworld G1
After=homelab-adventures.service
[Service]
WorkingDirectory=%h/homelab-adventures-g
ExecStart=/usr/bin/python3 -I -u %h/.local/share/adventures-jm/progress.py watch
NoNewPrivileges=yes
Restart=on-failure
RestartSec=60
UMask=0077
[Install]
WantedBy=default.target
"""
if __name__=='__main__':
    os.umask(0o077);os.chdir(b.ROOT)
    if sys.argv[1:]==['watch']:
        def stop(*_):raise SystemExit()
        signal.signal(signal.SIGTERM,stop)
        watch(b.setup())
    elif sys.argv[1:]==['install']:install(b.setup())
