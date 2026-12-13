"""Install or safely start the private G1 server. Extract only a pinned G1 archive."""
import argparse,fcntl,hashlib,ipaddress,json,os,re,shutil,socket,struct,subprocess as sp,sys,tempfile,time,uuid,zipfile
from pathlib import Path
G1='f5ba2ba8b30b819238034ed4a800031f46f3144c71fbb5b490530a2e8479eff4'
URL='https://raw.githubusercontent.com/JuanPipi/HomelabMesh/be9f49bcf428c85288a4ffad67b29eb9eaaac631/adventures/Homelab-Adventures-G1.zip'
svc='homelab-adventures.service'
home=Path.home()
root=home/'homelab-adventures-g'
unit=home/'.config/systemd/user'/svc
def require(ok,msg):
    if not ok:raise SystemExit(msg)
def getpack(folder):
    z=folder/'g1.zip'
    sp.run(['curl','--proto','=https','--proto-redir','=https','-fsSL','--retry','2','--max-time','90',URL,'-o',z],check=True)
    require(hashlib.sha256(z.read_bytes()).hexdigest()==G1,'Invalid installer checksum')
    with zipfile.ZipFile(z) as archive:archive.extractall(folder)
def request(ip):
    with socket.create_connection((ip,25666),4) as c:
        def read(n):
            b=b''
            while len(b)<n:
                piece=c.recv(n-len(b))
                if not piece:raise EOFError()
                b+=piece
            return b
        def num():
            x=0
            for i in range(5):
                b=read(1)[0];x|=(b&127)<<(7*i)
                if b<128:return x
            raise ValueError('Bad VarInt')
        host=ip.encode('ascii')
        c.sendall(bytes([7+len(host),0,255,5,len(host)])+host+struct.pack('>H',25666)+bytes([1,1,0]))
        size=num()
        require(0<size<=1048576 and num()==0,'Unexpected status packet')
        length=num()
        require(0<length<size,'Unexpected status size')
        answer=json.loads(read(length))
        require(answer['version']['protocol']==767 and 'Homelab Adventures' in str(answer['description']),'Different server on port 25666')
        return answer
def validate(folder,ip,uid):
    require(unit.is_file() and not unit.is_symlink() and not root.is_symlink(),'Unknown installation, stopped for review')
    service=unit.read_text()
    require(f'WorkingDirectory={root}\n' in service and f'ExecStart=/usr/bin/python3 -u {root}/control.py run ' in service,'Unrecognized service')
    for f in ['control.py','server.lock']:
        require((root/f).read_bytes()==(folder/f).read_bytes(),'Different installation: '+f)
    props=dict(line.split('=',1) for line in (root/'server.properties').read_text().splitlines() if '=' in line and not line.startswith('#'))
    for k,v in {'online-mode':'true','white-list':'true','server-port':'25666','server-ip':ip,'level-name':'world'}.items():
        require(props.get(k)==v,'Unexpected property: '+k)
    users=json.loads((root/'whitelist.json').read_text())
    require(len(users)==1 and uuid.UUID(users[0]['uuid'])==uid,'Different whitelist, preserving installation')
    pins=json.loads((folder/'server.lock').read_text())
    files={str(p.relative_to(root)) for p in [*root.glob('*.jar'),*root.glob('mods/*.jar')]}
    require(files==set(pins),'JAR set changed. No files overwritten.')
    for f,(_,h) in pins.items():
        with (root/f).open('rb') as src:require(hashlib.file_digest(src,'sha256').hexdigest()==h,'Changed JAR: '+f)
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('ip',type=ipaddress.IPv4Address)
    ap.add_argument('name')
    ap.add_argument('uuid',type=uuid.UUID)
    ap.add_argument('--accept-eula',action='store_true')
    args=ap.parse_args()
    require(args.accept_eula and os.getuid()!=0 and sys.version_info>=(3,12),'Accept Minecraft EULA, use normal user with Python 3.12+')
    require(args.ip.is_private and re.fullmatch('[a-zA-Z0-9_]{1,16}',args.name),'Invalid address or player')
    ip=str(args.ip)
    os.umask(0o077)
    lock=(home/'.adventures-deploy.lock').open('a')
    fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    require(shutil.which('curl'),'Requires curl')
    with tempfile.TemporaryDirectory() as tmp:
        folder=Path(tmp)
        getpack(folder)
        fresh=not unit.exists()
        if fresh:
            require(not unit.is_symlink() and not root.is_symlink(),'Unexpected symlink')
            if root.exists():
                pins=json.loads((folder/'server.lock').read_text())
                for p in root.rglob('*'):
                    name=str(p.relative_to(root))
                    require(not p.is_symlink() and (name=='mods' or name in pins or name in {'java.tar.gz','java.tar.partial'} or (name.endswith('.partial') and name[:-8]+'.jar' in pins)),'Previous files found, preserved: '+name)
            print('Installing verified G1 server, 64 mod JARs. This may take several minutes.',flush=True)
            sp.run([sys.executable,folder/'install.py',ip,args.name,args.uuid.hex,'accept-eula'],check=True)
        else:
            print('Existing server: checking files and preserving the world.',flush=True)
            validate(folder,ip,args.uuid)
            sp.run(['systemctl','--user','daemon-reload'],check=True)
            sp.run(['systemctl','--user','enable','--now',svc],check=True)
    if 'Linger=yes' not in sp.check_output(['loginctl','show-user',str(os.getuid()),'-p','Linger'],text=True):
        sp.run(['sudo','loginctl','enable-linger',str(os.getuid())],check=True)
    print('Waiting for Fabric and Minecraft 1.21.1...',flush=True)
    for i in range(180):
        state=sp.run(['systemctl','--user','is-active',svc],capture_output=True,text=True).stdout.strip()
        if state=='failed':break
        if state=='active' and (root/'ready').is_file():
            try:request(ip)
            except (OSError,EOFError,ValueError):pass
            else:
                if fresh:
                    sp.run([sys.executable,root/'control.py','pregen','512'],check=True)
                    print('Chunky 512 requested. Watch logs/latest.log for Task finished.')
                print('MINECRAFT OK',ip+':25666')
                return
        if i%6==0:print('Service:',state,'Elapsed:',i*5,'s',flush=True)
        time.sleep(5)
    sp.run(['journalctl','--user','-u',svc,'-n','25','--no-pager'])
    raise SystemExit('Unable to verify startup')
if __name__=='__main__':main()
