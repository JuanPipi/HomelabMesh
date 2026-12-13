"""Dedicated installation in the current user's home. Python 3.12+."""
import os, sys, json, re, fcntl, shutil, hashlib, socket, tarfile, uuid, ipaddress
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
import subprocess as sp
from fixes import fix
src=Path(__file__).resolve().parent
home=Path.home()
target=home/'homelab-adventures-g'
unit='homelab-adventures.service'
def check(ok,msg):
    if not ok:raise SystemExit(msg)
def digest(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def fetch(item):
    name,(url,sha)=item
    p=target/name
    p.parent.mkdir(exist_ok=True,parents=True)
    if p.exists():
        check(digest(p)==sha,'Unexpected file '+name)
        return
    tmp=p.with_suffix('.partial')
    sp.run(['curl','-A','JuanPipi/HomelabMesh/phaseG','--proto','=https','--proto-redir','=https','--retry','3','--max-time','300','-fsSL',url,'-o',str(tmp)],check=True)
    check(digest(tmp)==sha,'Checksum failed '+name)
    tmp.replace(p)
def runtime():
    java=shutil.which('java')
    if java and re.search(r'version "21[."]',sp.getoutput('java -version')):return java
    pin=json.loads((src/'java.lock').read_text())
    fetch(('java.tar.gz',pin))
    with tarfile.open(target/'java.tar.gz') as t:t.extractall(target/'runtime',filter='data')
    return str(next((target/'runtime').glob('*/bin/java')))
def main():
    os.umask(0o077)
    ip,name,uid,accept=sys.argv[1:]
    check(accept=='accept-eula' and os.getuid()!=0 and sys.version_info>=(3,12),'Need non-root Ubuntu Python 3.12 and explicit EULA')
    check(re.fullmatch('[a-zA-Z0-9_]{1,16}',name) and ipaddress.IPv4Address(ip).is_private,'Bad name or LAN address')
    uid=str(uuid.UUID(uid))
    service=home/'.config/systemd/user'/unit
    check(not service.exists() and not (target/'world/level.dat').exists(),'Existing installation. Use systemctl --user status '+unit)
    check(re.fullmatch('/[a-zA-Z0-9_./-]+',str(home)),'Unsupported home path')
    lock=home/'.homelabmesh-f8/pilot.lock'
    if lock.exists():
        guard=lock.open('a')
        try:fcntl.flock(guard,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except BlockingIOError:raise SystemExit('Close the F9 pilot first')
    with socket.socket() as s:s.bind((ip,25666))
    check(shutil.disk_usage(home).free>=10*1024**3,'Need 10 GiB free before launch')
    check(int(re.search(r'MemAvailable:\s+(\d+)',Path('/proc/meminfo').read_text())[1])>=9*1024**2,'Need 9 GiB available')
    target.mkdir(exist_ok=True)
    check(not target.is_symlink(),'Unexpected path')
    pins=json.loads((src/'server.lock').read_text())
    with ThreadPoolExecutor(4) as pool:list(pool.map(fetch,pins.items()))
    check({str(f.relative_to(target)) for f in [*target.glob('*.jar'),*target.glob('mods/*.jar')]}==set(pins),'Unexpected JAR')
    java=runtime()
    fix(target)
    for f in ['control.py','server.lock','backup.sh']:shutil.copyfile(src/f,target/f)
    (target/'fabric-server-launcher.properties').write_text('serverJar=server.jar\n')
    (target/'whitelist.json').write_text(json.dumps([{'uuid':uid,'name':name}]))
    (target/'server.properties').write_text(f'''server-ip={ip}
server-port=25666
white-list=true
enforce-whitelist=true
online-mode=true
enable-rcon=false
enable-query=false
enable-command-block=false
level-name=world
level-seed=20261213
difficulty=hard
gamemode=survival
pvp=true
max-players=10
view-distance=8
simulation-distance=4
motd=Homelab Adventures | Fabric 1.21.1
''')
    (target/'eula.txt').write_text('eula=true\n')
    service.parent.mkdir(parents=True,exist_ok=True)
    with service.open('x') as f:f.write(f'''[Unit]
Description=Homelab Adventures G
After=network-online.target
StartLimitIntervalSec=600
StartLimitBurst=3
[Service]
WorkingDirectory={target}
ExecStart=/usr/bin/python3 -u {target}/control.py run {java}
Restart=on-failure
RestartSec=30
TimeoutStopSec=180
KillMode=mixed
NoNewPrivileges=yes
UMask=0077
CPUWeight=1900
[Install]
WantedBy=default.target
''')
    sp.run(['systemctl','--user','daemon-reload'],check=True)
    sp.run(['systemctl','--user','enable','--now',unit],check=True)
    print('Starting',ip+':25666','Check logs/latest.log before connecting.')
if __name__=='__main__':main()
