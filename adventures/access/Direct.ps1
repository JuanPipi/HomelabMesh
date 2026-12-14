param([Parameter(Mandatory)][string]$Primary)
$ErrorActionPreference='Stop'
if($Primary -cnotmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z'){throw 'Revisar destino LAN'}
$code=@'
import os,sys,json,re,hashlib,subprocess as sp,shutil,time,uuid,tempfile,fcntl
from pathlib import Path as P
from urllib.request import urlopen
from urllib.error import HTTPError
os.umask(0o077)
os.chdir(P.home()/'homelab-adventures-g')
lock=open('.mixed.lock','a')
print('Esperando el cierre de instalaciones anteriores...')
fcntl.flock(lock,fcntl.LOCK_EX)
def state():
 return sp.check_output(['systemctl','--user','show',unit,'-p','ActiveState','--value'],text=True).strip()
def stopped():
 return state() in ('inactive','failed') and not P('ready').exists()

def check(ok,msg):
 if not ok:raise RuntimeError(msg)
unit='homelab-adventures.service'
def ctl(action):
 sp.run(['systemctl','--user',action,unit],check=True)
def props(p):
 return dict(l.split('=',1) for l in p.read_text().splitlines() if '=' in l and not l.startswith('#'))
def empty():
 check(P('ready').exists() and P('commands.pipe').is_fifo(),'Esperar a que inicie Minecraft')
 with P('logs/latest.log').open() as log:
  log.seek(0,2)
  fd=os.open('commands.pipe',os.O_WRONLY|os.O_NONBLOCK|os.O_NOFOLLOW)
  try:os.write(fd,b'list\n')
  finally:os.close(fd)
  for i in range(40):
   time.sleep(.25)
   m=re.search(r'Server thread/INFO\]: There are (\d+) of a max of \d+ players online:',log.read())
   if m:
    check(m[1]=='0','Hay jugadores conectados. Sali del juego.')
    return
  raise RuntimeError('Sin confirmacion de jugadores')
def write(p,b):
 with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as f:f.write(b)
 os.replace(f.name,p)
def main():
 server=P('server.properties')
 jar=P('mods/easyauth.jar')
 ops=P('ops.json')
 flags=['online-mode','white-list','enforce-whitelist','enforce-secure-profile']
 def off():return all(props(server).get(k)=='false' for k in flags)
 check(props(server).get('server-port')=='25666' and props(server).get('level-name')=='world','Revisar instancia')
 if not jar.exists() and off() and not json.loads(ops.read_text()) and P('ready').exists():
  print('Ya esta en modo directo');return
 check(jar.is_file() and hashlib.sha256(jar.read_bytes()).hexdigest()=='d38d7a9faf3ab446be4f1d073b92bd20669dd49d6bb7b5f89e8cf939671bf318','Revisar version EasyAuth')
 if not stopped():empty()
 backup=P('backups')/('direct-'+uuid.uuid4().hex)
 backup.mkdir(parents=True)
 print('Guardando. Copia:',backup)
 if not stopped():ctl('stop')
 check(stopped(),'Servicio aun activo')
 changed=False
 try:
  for p in (server,ops,P('whitelist.json')):
   shutil.copy2(p,backup/p)
   check(p.read_bytes()==(backup/p).read_bytes(),'Copia incompleta')
  s=server.read_text()
  for key in flags:
   s,n=re.subn('(?m)^'+key+'=.*$',key+'=false',s)
   check(n==1,'Revisar '+key)
  jar.rename(backup/jar.name)
  changed=True
  write(ops,b'[]')
  write(server,s.encode())
  ctl('reset-failed')
  ctl('start')
  print('Arrancando sin EasyAuth. Espera hasta 10 minutos.')
  for _ in range(300):
   time.sleep(2)
   check(state() not in ('failed','inactive'),'Fallo de inicio')
   if P('ready').exists():
    log=P('logs/latest.log').read_text(errors='replace')
    check('Done (' in log and '[EasyAuth]:' not in log and '- easyauth ' not in log and off() and not json.loads(ops.read_text()),'Revisar acceso')
    print('OK Minecraft directo, sin login ni whitelist. OP desactivado.')
    return
  raise RuntimeError('Tiempo agotado')
 except BaseException:
  if changed:
   ctl('stop')
   for p in (server,ops):write(p,(backup/p).read_bytes())
   (backup/jar.name).rename(jar)
  ctl('reset-failed')
  ctl('start')
  print('Arranque solicitado con configuracion anterior')
  raise
if __name__=='__main__':main()
'@
$cmd="base64 -di | systemd-run --user --pipe --wait --collect /usr/bin/python3 -I -u -"
[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($code)) | & ssh.exe -T -o StrictHostKeyChecking=yes -o ServerAliveInterval=15 $Primary $cmd
if($LASTEXITCODE -ne 0){throw 'Revisar la salida de PHYTRI'}
