"""Continue the existing G1 square only when empty. No world edits or new tasks."""
import hashlib,os,runpy,shutil,signal,subprocess,sys,time,json
from pathlib import Path
ROOT=Path.home()/'homelab-adventures-g'
UNIT='homelab-idle-chunky.service'
GAME=Path('/usr/local/sbin/homelab-game-mode.py')
TASK=Path('config/chunky/tasks/minecraft/overworld.properties')
LOG=Path('logs/latest.log')
PIPE=Path('commands.pipe')
IDLE=120
MIN_FREE=25*2**30

def fields(path):
    return dict(line.split('=',1) for line in path.read_text().splitlines() if '=' in line and not line.startswith('#'))

def task_ok():
    d=fields(TASK)
    return (d.get('world')=='minecraft:overworld' and d.get('cancelled')=='false'
            and d.get('shape')=='square' and float(d['radius'])==512
            and float(d['center-x'])==float(d['center-z'])==0 and 0<=int(d['chunks'])<4225)

def send(action):
    if not PIPE.is_fifo():raise RuntimeError('No control pipe')
    fd=os.open(PIPE,os.O_WRONLY|os.O_NONBLOCK|os.O_NOFOLLOW)
    try:os.write(fd,('chunky '+action+' minecraft:overworld\n').encode())
    finally:os.close(fd)
    print('Sent',action,flush=True)

def setup():
    if hashlib.sha256(GAME.read_bytes()).hexdigest()!='debe936ac19abc5ffbc641b0356cd09240471571cce0671283eb821d7ff5d2c6':
        raise RuntimeError('Check Game Mode version')
    if hashlib.sha256(Path('mods/chunky.jar').read_bytes()).hexdigest()!='3412b170247dde7351e0945d857e713bedf6fae05ab300aa74d06ffbde0ca07e':
        raise RuntimeError('Check Chunky version')
    cfg=json.loads(Path('config/chunky/config.json').read_text())
    if cfg['continueOnRestart'] or cfg['silent'] or cfg['language']!='en':raise RuntimeError('Check Chunky config')
    props=fields(Path('server.properties'))
    if props['server-port']!='25666':raise RuntimeError('Unexpected port')
    count=runpy.run_path(str(GAME))['players']
    return lambda:count(props['server-ip'])

def ready():
    return Path('ready').exists() and PIPE.is_fifo() and LOG.is_file()

def watch(count):
    empty=None
    owned=False
    stream=None
    pending=None
    try:
        while True:
            time.sleep(2)
            if not ready():
                empty=None
                if owned:send('pause')
                owned=False
                if stream:stream.close();stream=None
                continue
            if stream and os.fstat(stream.fileno()).st_ino!=LOG.stat().st_ino:
                stream.close();stream=None
            if not stream:
                stream=LOG.open(errors='replace')
                stream.seek(0,2)
                empty=None
            for line in stream:
                if 'Server thread/INFO]: [Chunky] ' not in line:continue
                if 'Task finished for minecraft:overworld.' in line:
                    owned=False
                    print('Finished')
                    return
                if 'Task paused for minecraft:overworld.' in line and owned:
                    owned=False
                    print('Manual pause detected. Stopping automation.')
                    return
                if 'Task continuing for minecraft:overworld.' in line:pending=None
            try:n=count()
            except Exception:n=None
            now=time.monotonic()
            safe=n==0 and shutil.disk_usage('.').free>=MIN_FREE
            if not safe:
                empty=None
                if owned:
                    send('pause')
                    owned=False
                continue
            if owned:
                if pending and now-pending>45:
                    print('No confirmation. Pausing and exiting.')
                    return
                continue
            if empty is None:empty=now
            if now-empty<IDLE:continue
            if not task_ok():
                print('No eligible unfinished 512-block task')
                return
            owned=True
            pending=now
            send('continue')
    finally:
        if owned:send('pause')
        if stream:stream.close()

def install(count):
    if not ready() or not task_ok():sys.exit('Requires live G1 with unfinished 512-block task')
    print('Online:',count(),'Saved chunks:',fields(TASK)['chunks'])
    dest=ROOT/'idle-chunky.py'
    unit=Path.home()/'.config/systemd/user'/UNIT
    if unit.exists() or dest.exists():sys.exit('Already installed, check systemctl --user status '+UNIT)
    with dest.open('xb') as f:f.write(Path(__file__).read_bytes())
    with unit.open('x') as f:f.write(f"""[Unit]
Description=Homelab Adventures idle pre-generation
After=homelab-adventures.service
[Service]
WorkingDirectory=%h/homelab-adventures-g
ExecStart=/usr/bin/python3 -I -u %h/homelab-adventures-g/idle-chunky.py watch
NoNewPrivileges=yes
Restart=on-failure
RestartSec=30
UMask=0077
[Install]
WantedBy=default.target
""")
    for args in (['daemon-reload'],['enable','--now',UNIT],['is-active',UNIT]):
        subprocess.run(['systemctl','--user',*args],check=True)
    print('Idle Chunky enabled. Waiting for 120 seconds without players.')

if __name__=='__main__':
    os.chdir(ROOT)
    os.umask(0o077)
    if sys.argv[1:]==['install','--resume-512']:install(setup())
    elif sys.argv[1:]==['watch']:
        def stop(*args):raise SystemExit(0)
        signal.signal(signal.SIGTERM,stop)
        watch(setup())
    else:sys.exit('install --resume-512 | watch')
