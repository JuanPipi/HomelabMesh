param([Parameter(Mandatory)][string]$Primary,[ValidateSet('Install','Status','Pause','Sample')][string]$Mode='Install')
$ErrorActionPreference='Stop'
if($Primary -cnotmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z'){throw 'Revisar destino LAN'}
$Mode=(Get-Culture).TextInfo.ToTitleCase($Mode.ToLowerInvariant())
$code=@'
import sys,os,time,hashlib,subprocess as sp,fcntl,json,runpy
from pathlib import Path as P
os.umask(0o077)
home=P.home()
jm=home/'.local/share/adventures-jm'
os.chdir(home/'homelab-adventures-g')
lock=open('.phase-o.lock','a')
fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
for k,h in {'base.py': '82c9f45796521eac478503321189aec6c8ed21b4a5b9d45c54820f09e61f3e5d', 'terrain.py': 'ec0dc88baed8ab2a8b3e53eda59ddd94ffc53d8ce7fbedfd4f2762943f942ee3', 'progress.py': 'ed539af3d06fdf376b16f01d1ea7523f6d47c8143cc87744d46dfb78d0953756'}.items():
 if hashlib.sha256((jm/k).read_bytes()).hexdigest()!=h:sys.exit('Revisar version instalada de '+k)
sys.path.insert(0,str(jm))
import base as b,progress as j
script=jm/'phase_o.py'
unit=home/'.config/systemd/user'/j.UNIT
conf=unit.with_name(j.UNIT+'.d')/'phase-o.conf'
drop="""[Service]
ExecStart=
ExecStart=/usr/bin/python3 -I -u %h/.local/share/adventures-jm/phase_o.py watch
ExecStopPost=/usr/bin/python3 -I -u %h/.local/share/adventures-jm/phase_o.py pause
RestartSec=15
"""
code=r'''
import os,sys,re,time,json,signal,shutil,subprocess as sp
from pathlib import Path as P
sys.path.insert(0,str(P(__file__).resolve().parent))
import progress as j,base as b,terrain as t

WAIT=120
WORLD='minecraft:overworld'
JOIN=re.compile(r'^\[\d\d:\d\d:\d\d\] \[[^]]+/INFO\]: (?:UUID of player \w+ is |\w+\[.*\] logged in with entity id |\w+ joined the game)')
def send(msg):
    if not b.PIPE.is_fifo():raise RuntimeError('No FIFO')
    fd=os.open(b.PIPE,os.O_WRONLY|os.O_NONBLOCK|os.O_NOFOLLOW)
    try:
        buf=(msg+'\n').encode()
        if os.write(fd,buf)!=len(buf):raise IOError('Short write')
    finally:os.close(fd)

def pause():
    if b.ready():send('chunky pause '+WORLD)
def dispatch(r,action):
    if action=='resume' and r in j.STEPS:cmd='continue '+WORLD
    elif action=='start' and r in (1000,3000,5000):cmd=f'start {WORLD} square 0 0 {r}'
    else:raise ValueError((r,action))
    send('execute unless entity @a run chunky '+cmd)
def status():
    print('Servicio',sp.getoutput('systemctl --user is-active adventures-progress.service'))
    print('Estado',j.STATE.read_text() if j.STATE.exists() else 'sin registro')
    if b.TASK.exists():
        print('Radio / reanudable',j.task(),'chunks guardados',b.fields(b.TASK).get('chunks'))
    print('GiB libres',round(shutil.disk_usage('.').free/t.G,2))
    print('DH Overworld MiB incl. WAL',round(sum(p.stat().st_size for p in P('world/data').glob('DistantHorizons.sqlite*'))/2**20,2))
    if b.ready():
        with b.LOG.open(errors='replace') as log:
            log.seek(0,2)
            send('list\ntick query\nchunky progress')
            time.sleep(3)
            for l in log:
                if any(s in l for s in ('players online','Average time per tick','Percentiles:', '[Chunky]')):print(l.strip())

def watch(count):
    since=None
    while True:
        time.sleep(2)
        if not j.idle(count):
            since=None
            continue
        now=time.monotonic()
        if since is None:
            since=now
            print('Servidor vacio. Esperando',WAIT,'segundos')
        if now-since<WAIT:continue
        since=None
        r,action=j.plan()
        if action=='done':
            print('Objetivo completado',r)
            return
        report=t.measure()
        print('Radio',r,'espacio',report['projections'][r])
        if not report['projections'][r]['allowed']:
            print('Sin margen de almacenamiento o muestra insuficiente')
            time.sleep(600)
            continue
        with b.LOG.open(errors='replace') as log:
            log.seek(0,2)
            if not j.idle(count) or j.plan()!=(r,action):continue
            if not run_stage(count,r,action,log):return

def run_stage(count,r,action,log):
    try:
        dispatch(r,action)
        j.record(r,'requested')
        start=time.monotonic()
        last=start
        check_at=0
        stopping=False
        while True:
            time.sleep(.25)
            if not b.ready() or os.fstat(log.fileno()).st_ino!=b.LOG.stat().st_ino:
                raise RuntimeError('Minecraft reiniciado o log rotado')
            now=time.monotonic()
            for line in log:
                if JOIN.match(line) and not stopping:
                    pause()
                    stopping=True
                    check_at=now+2
                if not re.match(r'^\[\d\d:\d\d:\d\d\] \[[^\]]+/INFO\]: \[Chunky\] ',line):continue
                if j.finished(line,r):
                    j.record(r,'done')
                    return r!=5000
                if 'Task paused for '+WORLD in line or 'Task stopped for '+WORLD in line:
                    j.record(r,'waiting')
                    return True
                if 'Task running for '+WORLD in line or 'Task continuing for '+WORLD in line or 'Task started in '+WORLD in line:
                    last=now
            if now-last>90:
                print('Sin confirmacion reciente de Chunky. Pausando.')
                j.record(r,'waiting')
                return True
            if now>=check_at:
                if not stopping:
                    send('execute if entity @a run chunky pause '+WORLD)
                    stopping=not j.idle(count)
                if stopping:pause()
                check_at=now+2
    finally:
        pause()

if __name__=='__main__':
    os.chdir(b.ROOT)
    os.umask(0o077)
    if sys.argv[1]=='status':status()
    elif sys.argv[1]=='pause':pause()
    elif sys.argv[1]=='watch':
        def stop(*_):raise SystemExit()
        signal.signal(signal.SIGTERM,stop)
        pause()
        watch(b.setup())
'''
compile(code,str(script),'exec')
api=dict(__name__='controller',__file__=str(script))
exec(code,api)
def ctl(*args):
 sp.run(['systemctl','--user',*args],check=True)
def active(name):
 return sp.run(['systemctl','--user','is-active','--quiet',name]).returncode==0
def put(path,data):
 path.parent.mkdir(exist_ok=True)
 if path.exists():
  if path.read_text()!=data:sys.exit('Archivo diferente: '+str(path))
  return
 with path.open('x') as f:f.write(data)
mode=sys.argv[1]
if mode=='Status':
 api['status']()
elif mode=='Sample':
 exec("import os,statistics,re,time,subprocess\nfrom pathlib import Path\nos.chdir(Path.home()/'homelab-adventures-g')\nvalues=[]\nwith open('logs/latest.log',errors='replace') as f:\n f.seek(0,2)\n for i in range(6):\n  start=time.monotonic()\n  subprocess.run(['/usr/bin/python3','control.py','status'],check=True)\n  time.sleep(7)\n  lines=f.read()\n  p=re.findall(r'There are (\\d+) of a max',lines)\n  avg=re.findall(r'Average time per tick: ([0-9.]+)ms',lines)\n  pct=re.findall(r'P95: ([0-9.]+)ms P99: ([0-9.]+)ms',lines)\n  if avg and p and pct:\n   row=(p[-1],float(avg[-1]),float(pct[-1][0]),float(pct[-1][1]))\n   print('players=%s mean=%.1f P95=%.1f P99=%.1f ms'%row,flush=True)\n   values.append(row)\n  time.sleep(max(0,10-time.monotonic()+start))\nif not values:raise SystemExit('No valid samples')\nprint('samples',len(values),'median of means',statistics.median(r[1] for r in values),'worst sample P95',max(r[2] for r in values))")
else:
 if unit.read_text().strip()!=j.service.strip():sys.exit('Revisar unidad J')
 if mode=='Pause':
  ctl('disable','--now',j.UNIT)
  api['pause']()
  print('Pausa solicitada. Para reactivar usar Install.')
 else:
  if active(b.UNIT):sys.exit('Existe otro controlador de Chunky activo')
  count=b.setup()
  if not b.ready():sys.exit('Esperar a Minecraft')
  print('Jugadores',count(),'Plan',j.plan())
  put(script,code)
  put(conf,drop)
  ctl('daemon-reload')
  ctl('enable',j.UNIT)
  ctl('restart',j.UNIT)
  time.sleep(2)
  ctl('is-active',j.UNIT)
  print('Fase O activa. Espera 120 s sin jugadores por etapa.')
 api['status']()
'@
[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($code)) | & ssh.exe -T -o StrictHostKeyChecking=yes -o ServerAliveInterval=15 $Primary "base64 -di | python3 -I -u - $Mode"
if($LASTEXITCODE){throw 'Revisar salida de PHYTRI'}
