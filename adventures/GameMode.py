"""Minecraft G1, Ubuntu 24.04 / cgroup v2. Install with sudo python3 -I GameMode.py install LAN_IP."""
import ipaddress, json, os, re, socket, struct, subprocess, sys, time
from pathlib import Path

DOCKER = ('linkedin-publisher','social-publisher','phytri-outreach','encaja-index-index-1','social-login-browser')
UNITS = ('casaos-cams-update.timer','camaras-registro.timer','phytri-outreach-update.timer',
         'casaos-cams-update.service','camaras-registro.service','phytri-outreach-update.service','casaos-cams.service')
STATE = Path('/var/lib/homelab-game-mode/held.json')
BIN = Path('/usr/local/sbin/homelab-game-mode.py')
UNIT = Path('/etc/systemd/system/homelab-game-mode.service')
PORT = 25666

def players(ip):
    with socket.create_connection((ip,PORT),timeout=3) as s:
        deadline=time.monotonic()+4
        def read(n):
            buf=bytearray()
            while len(buf)<n:
                s.settimeout(max(.01, deadline-time.monotonic()))
                if time.monotonic()>deadline: raise TimeoutError()
                data=s.recv(n-len(buf))
                if not data: raise EOFError()
                buf.extend(data)
            return buf
        def num():
            value=0
            for i in range(5):
                b=read(1)[0]
                value|=(b&127)<<(7*i)
                if b<128:return value
            raise ValueError('VarInt')
        host=ip.encode('ascii')
        s.sendall(bytes([7+len(host),0,255,5,len(host)])+host+struct.pack('>H',PORT)+bytes([1,1,0]))
        size=num()
        if not 0<size<=1048576 or num()!=0: raise ValueError('packet')
        length=num()
        if not 0<length<size: raise ValueError('length')
        j=json.loads(read(length))
        n=j['players']['online']
        if j['version']['protocol']!=767 or 'Homelab Adventures' not in str(j['description']) or type(n)!=int or n<0:
            raise ValueError('Unexpected Minecraft status')
        return n

def cmd(*args):
    return subprocess.run(args,check=True,text=True,capture_output=True,timeout=8).stdout.strip()

def containers():
    result={}
    lines=cmd('/usr/bin/docker','ps','--no-trunc','--format','{{.Names}} {{.ID}} {{.State}}')
    for line in lines.splitlines():
        name,ident,state=line.split()
        if name in DOCKER and state in ('running','paused') and re.fullmatch('[0-9a-f]{64}',ident):
            result[name]=(ident,state=='paused')
    return result

def services():
    result={}
    units=cmd('systemctl','show','-p','Id,ActiveState,FreezerState,InvocationID,LoadState',*UNITS)
    for block in units.split('\n\n'):
        info=dict(line.split('=',1) for line in block.splitlines() if '=' in line)
        name=info.get('Id')
        if name not in UNITS or info.get('LoadState')!='loaded':continue
        if name.endswith('.timer'):
            if info['ActiveState'] in ('active','inactive'):
                result[name]=(boot(),info['ActiveState']=='inactive')
        elif info['ActiveState']=='active' and info.get('InvocationID') and info.get('FreezerState') in ('running','frozen'):
            result[name]=(info['InvocationID'],info['FreezerState']=='frozen')
    return result

def snapshot():return {**containers(),**services()}

def boot():return Path('/proc/sys/kernel/random/boot_id').read_text().strip()

def change(name,ident,pause):
    if name in DOCKER:cmd('/usr/bin/docker','pause' if pause else 'unpause',ident)
    elif name in UNITS:
        actions=('start','stop') if name.endswith('.timer') else ('thaw','freeze')
        cmd('systemctl',actions[pause],name)
    else:raise ValueError('Unknown service')
    print('PAUSE' if pause else 'RESUME',name,flush=True)

def save(held):
    tmp=STATE.with_suffix('.new')
    tmp.write_text(json.dumps(held))
    tmp.replace(STATE)

def reconcile(pause):
    held=json.loads(STATE.read_text()) if STATE.exists() else {}
    if not pause and not held:return
    current={}
    order=()
    for read,names in [(services,UNITS),(containers,DOCKER)]:
        try:current.update(read())
        except Exception as e:
            print('Unavailable',read.__name__,e,flush=True)
            continue
        order+=names
    for name in order if pause else reversed(order):
        ident,frozen=current.get(name,(None,False))
        if name in held and held[name]!=ident:
            del held[name]
            save(held)
        if ident is None:continue
        if pause and not frozen:
            held[name]=ident
            save(held)
            try:change(name,ident,True)
            except (OSError,subprocess.SubprocessError) as e:print(name,e,flush=True)
        elif not pause and name in held:
            if frozen:
                try:change(name,ident,False)
                except (OSError,subprocess.SubprocessError) as e:
                    print(name,e,flush=True)
                    continue
            del held[name]
            save(held)
    if not pause and held:raise RuntimeError('Restore pending')

class Policy:
    def __init__(self):
        self.zero=0
        self.last=time.monotonic()
    def decide(self,count,now):
        if count is None:
            self.zero=0
            return False if now-self.last>=60 else None
        self.last=now
        if count>0:
            self.zero=0
            return True
        self.zero+=1
        return False if self.zero>=2 else None

def watch(ip):
    policy=Policy()
    previous='start'
    while True:
        try:n=players(ip)
        except Exception as e:
            if previous is not None:print('Minecraft unavailable',type(e).__name__,flush=True)
            n=None
        if previous!=n:print('Online',n,flush=True)
        previous=n
        action=policy.decide(n,time.monotonic())
        if action is not None:
            try:reconcile(action)
            except Exception as e:print('Retrying',e,flush=True)
        time.sleep(5)

def install(ip):
    addr=ipaddress.IPv4Address(ip)
    if not addr.is_private or addr.is_loopback:raise ValueError('LAN IPv4 required')
    if not Path('/sys/fs/cgroup/cgroup.controllers').exists():sys.exit('Requires cgroup v2')
    print('Online',players(ip),flush=True)
    print('Detected',sorted(snapshot()),flush=True)
    if UNIT.exists() or BIN.exists():sys.exit('Already installed or path occupied')
    BIN.parent.mkdir(parents=True,exist_ok=True)
    with BIN.open('xb') as f:f.write(Path(__file__).read_bytes())
    BIN.chmod(0o755)
    with UNIT.open('x') as f:f.write(f"""[Unit]
Description=Homelab Adventures player priority
After=docker.service network-online.target
StartLimitIntervalSec=0
[Service]
Type=simple
StateDirectory=homelab-game-mode
StateDirectoryMode=0700
ExecStart=/usr/bin/python3 -I -u {BIN} watch {ip}
ExecStopPost=/usr/bin/python3 -I -u {BIN} restore
Restart=always
RestartSec=5
TimeoutStopSec=120
NoNewPrivileges=yes
ProtectHome=yes
ProtectSystem=strict
PrivateTmp=yes
RestrictAddressFamilies=AF_UNIX AF_INET
UMask=0077
[Install]
WantedBy=multi-user.target
""")
    cmd('systemctl','daemon-reload')
    cmd('systemctl','enable','--now',UNIT.name)
    time.sleep(4)
    print(cmd('systemctl','is-active',UNIT.name))
    print(cmd('journalctl','-u',UNIT.name,'-n','20','--no-pager'))

if __name__=='__main__':
    os.environ['PATH']='/usr/sbin:/usr/bin:/sbin:/bin'
    if os.geteuid()!=0:sys.exit('Requires sudo')
    if sys.argv[1]=='install': install(sys.argv[2])
    elif sys.argv[1]=='watch': watch(sys.argv[2])
    elif sys.argv[1]=='restore': reconcile(False)
    else:sys.exit('install LAN_IP | watch LAN_IP | restore')
