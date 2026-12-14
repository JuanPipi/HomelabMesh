param([Parameter(Mandatory)][string]$Primary,[Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_]{3,16}\z')][string]$Owner,[string[]]$Offline=@(),[string[]]$Premium=@())
$ErrorActionPreference='Stop'
if($Primary -cnotmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z'){throw 'Revisar destino LAN'}
foreach($n in ($Offline+$Premium)){if($n -cnotmatch '^[A-Za-z0-9_]{3,16}\z'){throw 'Nombre invalido'}}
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
def ident(name,kind):
 check(re.fullmatch('[A-Za-z0-9_]{3,16}',name),'Nombre invalido')
 try:
  with urlopen('https://api.minecraftservices.com/minecraft/profile/lookup/name/'+name,timeout=15) as r:
   d=json.load(r)
 except HTTPError as e:
  if e.code!=404 or kind!='offline':raise
  return str(uuid.UUID(bytes=hashlib.md5(('OfflinePlayer:'+name).encode()).digest(),version=3))
 check(kind=='premium' and d['name']==name,'Nombre ocupado o mayusculas incorrectas: '+name)
 return str(uuid.UUID(d['id']))
def same(a,b):
 def norm(v):
  rows=json.loads(v) if isinstance(v,(str,bytes)) else v
  check(isinstance(rows,list),'Lista de acceso invalida')
  return sorted(json.dumps(r,sort_keys=True) for r in rows)
 return norm(a)==norm(b)
def main():
 jar=P('mods/easyauth.jar')
 cfg=P('config/EasyAuth')
 wl=P('whitelist.json')
 server=P('server.properties')
 h='d38d7a9faf3ab446be4f1d073b92bd20669dd49d6bb7b5f89e8cf939671bf318'
 settings={'main.conf': 'premium-auto-login=true\noffline-by-default=false\nfloodgate-auto-login=false\nsession-timeout=-1\nmax-login-tries=3\nkick-timeout=60\nreset-login-attempts-timeout=120\nenable-global-password=false\nsingle-use-global-password=false\nhide-player-coords=false\nvanish-until-auth=true\nworld-spawn {\n    dimension="minecraft:overworld"\n    x=0.0\n    y=64.0\n    z=0.0\n    yaw=0\n    pitch=0\n}\ndebug=false\nconfig-version=8\n', 'extended.conf': 'allow-chat=false\nallow-commands=false\nallowed-commands=[]\nallow-movement=false\nallow-block-interaction=false\nallow-entity-interaction=false\nallow-block-breaking=false\nallow-entity-attacking=false\nallow-item-dropping=false\nallow-item-moving=false\nallow-item-using=false\nallow-custom-packets-for-non-op=false\nallow-custom-packets=false\nallowed-custom-packets=[]\nallow-all-packets=false\nhide-inventory=true\nplayer-invulnerable=true\nplayer-ignored=true\nteleportation-timeout-ms=20\naliases {\n    login=true\n    register=true\n}\ntry-portal-rescue=true\nmin-password-length=12\nmax-password-length=-1\nusername-regexp="^[a-zA-Z0-9_]{3,16}$"\nfloodgate-bypass-regex=true\nprevent-another-location-kick=true\nforced-offline-uuid=false\nskip-all-auth-checks=false\nskip-all-auth-checks-not-for-registered-players=true\nskip-all-auth-checks-not-for-operators=true\nallow-case-insensitive-username=false\nauthentication-prompt-interval=10\nmojang-api-settings {\n    url="https://api.minecraftservices.com/minecraft/profile/lookup/name/"\n    connection-timeout=5000\n    read-timeout=5000\n}\nlog-player-registration=false\nlog-player-login=false\nprevent-offline-players-with-online-usernames=true\ncheck-offline-players-with-online-usernames=false\nip-limit {\n    enabled=false\n    max-accounts-per-ip=2\n    block-excess-registration=true\n    notify-admins=true\n    exempt-ips=[\n        "127.0.0.1",\n        localhost\n    ]\n    cache-expiry-seconds=300\n    max-concurrent-sessions-per-ip=-1\n    exempt-online-players=false\n}\n', 'storage.conf': 'database-type=sqlite\nsqlite {\n sqlite-path="EasyAuth/easyauth.db"\n sqlite-table=easyauth\n}\n', 'technical.conf': '{}\n', 'translation.conf': '{}\n'}
 raw=server.read_text()
 def value(k,default):
  lines=[l for l in raw.splitlines() if re.match(r'^\s*'+re.escape(k)+r'(?=[\s=:]|$)',l)]
  check(len(lines)<=1,'Propiedad duplicada: '+k)
  if not lines:return default
  m=re.fullmatch(r'\s*'+re.escape(k)+r'\s*[:=]\s*(.*?)\s*',lines[0])
  check(m,'Formato desconocido: '+k)
  return m[1]
 flags={'online-mode':'true','white-list':'false','enforce-whitelist':'false','enforce-secure-profile':'true'}
 current={k:value(k,v).lower() for k,v in flags.items()}
 print('Configuracion detectada',current)
 check(all(v in ('true','false') for v in current.values()),'Booleano desconocido')
 check(value('server-port','25565')=='25666' and value('level-name','world')=='world','Revisar mundo o puerto')
 orig=wl.read_bytes()
 ops=P('ops.json')
 oldops=ops.read_bytes()
 people=json.loads(orig)
 admins=json.loads(oldops)
 owner=sys.argv[3]
 repair=any(current[k]!='true' for k in list(flags)[:3])
 if repair:
  check(owner and not jar.exists(),'Falta -Owner o ya existe EasyAuth')
  uid=ident(owner,'premium')
  check(uuid.UUID(uid).version==4,'Perfil premium invalido')
  offline=str(uuid.UUID(bytes=hashlib.md5(('OfflinePlayer:'+owner).encode()).digest(),version=3))
  data=P('world/playerdata')
  print('Inventario premium:',(data/(uid+'.dat')).exists(),'offline:',(data/(offline+'.dat')).exists(),'Whitelist:',len(people),'Ops:',len(admins))
  check(all(p['name']==owner and p['uuid'] in (uid,offline) for p in people),'Otra identidad en whitelist')
  check(all(p['name']==owner and p['uuid'] in (uid,offline) for p in admins),'Hay otro operador. Revisar ops.json antes de continuar.')
  admins=[p for p in admins if p['uuid']==uid]
  check(len(admins)==1,'No se pudo confirmar un unico operador premium')
  owner_ids=(uid,offline)
  people=[dict(name=owner,uuid=uid)]
 check(people and all(uuid.UUID(p['uuid']).version==4 for p in admins),'Revisar acceso y operadores')
 def updated():
  lines=raw.splitlines()
  for k in flags:
   lines=[l for l in lines if not re.match(r'^\s*'+re.escape(k)+r'(?=[\s=:]|$)',l)]
   lines.append(k+'='+('false' if k=='enforce-secure-profile' else 'true'))
  return ('\n'.join(lines)+'\n').encode()
 check(not any(p!=jar and 'easyauth' in p.name.lower() for p in P('mods').glob('*.jar')),'EasyAuth duplicado')
 fresh=not jar.exists()
 if fresh:
  check(not cfg.exists() and not P('EasyAuth').exists(),'Ya existen datos de EasyAuth')
  check(all(uuid.UUID(p['uuid']).version==4 for p in people),'Revisar lista premium')
  print('Descargando EasyAuth 3.4.4')
  with urlopen('https://cdn.modrinth.com/data/aZj58GfX/versions/bga5lUKd/easyauth-mc1.21-3.4.4.jar',timeout=120) as r:b=r.read()
 else:b=jar.read_bytes()
 check(hashlib.sha256(b).hexdigest()==h,'SHA-256 EasyAuth incorrecto')
 for kind,names in zip(['offline','premium'],sys.argv[1:]):
  for name in filter(None,names.split(',')):
   uid=ident(name,kind)
   matches=[p for p in people if p['name'].lower()==name.lower() or p['uuid']==uid]
   row={'uuid':uid,'name':name}
   if matches:check(matches==[row],'Conflicto de identidad')
   else:people.append(row)
 def verify():
  for path,key,value in [('main','premium-auto-login','true'),('main','session-timeout','-1'),('main','offline-by-default','false'),('extended','forced-offline-uuid','false'),('extended','prevent-offline-players-with-online-usernames','true'),('extended','min-password-length','12')]:
   check(props(cfg/(path+'.conf')).get(key)==value,'Revisar '+key)
 missing=[]
 if not fresh:
  verify()
  missing=[k for k in settings if not (cfg/k).exists()]
  if missing:
   check('storage.conf' in missing and not P('EasyAuth/easyauth.db').exists(),'Revisar almacenamiento existente')
   print('Reparando',missing)
  else:
   check(props(cfg/'storage.conf').get('database-type')=='sqlite','Revisar almacenamiento')
  if not missing and not stopped() and people==json.loads(wl.read_text()):
   check(P('ready').exists() and '[EasyAuth]: EasyAuth mod' in P('logs/latest.log').read_text(errors='replace'),'Comprobar arranque')
   print('EasyAuth ya instalado');return
 check(shutil.disk_usage('.').free>5*2**30,'Poco disco')
 if not stopped():
  for _ in range(300):
   if stopped() or P('ready').exists():break
   time.sleep(2)
  if not stopped():empty()
 backup=P('backups')/('mixed-'+uuid.uuid4().hex)
 backup.mkdir(parents=True)
 print('Guardando y reiniciando. Backup',backup)
 if not stopped():ctl('stop')
 check(stopped(),'Comprobar cierre')
 changed=False
 try:
  check(not P('ready').exists(),'Servicio aun activo')
  # Preserve the final properties written by Minecraft. Revalidate inputs
  # used in the plan, including protections and both sets of identities.
  final=server.read_text()
  keys=list(flags)+['server-port','level-name','server-ip','enable-rcon','enable-query','enable-command-block']
  defaults=dict(flags,**{'server-port':'25565','level-name':'world','server-ip':'','enable-rcon':'false','enable-query':'false','enable-command-block':'false'})
  before={k:value(k,defaults[k]) for k in keys}
  raw=final
  changes=[k for k in keys if before[k]!=value(k,defaults[k])]
  if not same(wl.read_bytes(),orig):changes.append('whitelist.json')
  if not same(ops.read_bytes(),oldops):changes.append('ops.json')
  check(not changes,'Cambios reales durante cierre: '+', '.join(changes))
  check(jar.exists()!=fresh and (not fresh or not cfg.exists()),'Cambio de EasyAuth durante cierre')
  print('Identidades, permisos y propiedades de acceso verificados')
  if repair:
   for folder in ('playerdata','stats','advancements'):
    for user in owner_ids:
     for f in (P('world')/folder).glob(user+'.*'):
      check(f.is_file() and not f.is_symlink(),'Archivo inesperado')
      dest=backup/f
      dest.parent.mkdir(parents=True,exist_ok=True)
      shutil.copy2(f,dest)
      check(f.read_bytes()==dest.read_bytes(),'Error en copia de jugador')
   print('Copias de jugador verificadas. Se conserva cada UUID por separado.')
  for p in (server,wl,P('ops.json')):shutil.copy2(p,backup/p)
  check((backup/wl).read_bytes()==wl.read_bytes(),'Backup incompleto')
  if not fresh:shutil.copytree(cfg,backup/'config-EasyAuth')
  changed=True
  for k in missing:
   with (cfg/k).open('x') as f:f.write(settings[k])
  if fresh:
   cfg.mkdir()
   for k,v in settings.items():write(cfg/k,v.encode())
   write(jar,b)
  if repair:write(ops,json.dumps(admins).encode())
  if repair or current['enforce-secure-profile']!='false':write(server,updated())
  if not same(wl.read_bytes(),people):write(wl,json.dumps(people).encode())
  ctl('reset-failed')
  print('Iniciando Minecraft, espera hasta 10 minutos...')
  ctl('start')
  for i in range(300):
   time.sleep(2)
   if state() in ('failed','inactive'):
    print(*[l[:210] for l in P('logs/latest.log').read_text(errors='replace').splitlines() if 'Caused by:' in l][-3:],sep='\n')
    raise RuntimeError('Fallo de arranque')
   if P('ready').exists():
    log=P('logs/latest.log').read_text(errors='replace')
    check('[EasyAuth]: EasyAuth mod' in log and 'easyauth 3.4.4' in log and 'Done (' in log,'EasyAuth no confirmado')
    check(all(props(server).get(k)==v for k,v in {'online-mode':'true','white-list':'true','enforce-whitelist':'true','enforce-secure-profile':'false'}.items()),'Verificar propiedades')
    check(same(ops.read_bytes(),admins),'Revisar ops')
    verify()
    check(P('EasyAuth/easyauth.db').is_file(),'Falta base SQLite')
    check(props(cfg/'storage.conf').get('database-type')=='sqlite','Revisar almacenamiento')
    check(same(wl.read_bytes(),people),'Verificar whitelist')
    print('OK EasyAuth 3.4.4, lista privada:',[p['name'] for p in people]);return
  raise RuntimeError('Timeout')
 except BaseException:
  if changed:
   ctl('stop')
   if repair:
    write(server,updated())
    write(wl,json.dumps([dict(name=owner,uuid=owner_ids[0])]).encode())
    write(ops,json.dumps(admins).encode())
   else:
    for p in (server,wl):write(p,(backup/p).read_bytes())
   if fresh:
    for p in (jar,cfg,P('EasyAuth')):
     if p.exists():p.rename(backup/('failed-'+str(p).replace('/','-')))
  if repair and not changed:
   print('Copia no confirmada. Servicio detenido para evitar acceso sin verificar.')
   raise
  if missing:
   print('Arranque fallido. Servicio detenido, copia en',backup)
   raise
  ctl('start')
  print('Arranque solicitado sin el cambio de EasyAuth. Verificar servicio.')
  raise
if __name__=='__main__':main()
'@
$off=$Offline -join ','
$paid=$Premium -join ','
$cmd="base64 -di | systemd-run --user --pipe --wait --collect /usr/bin/python3 -I -u - '$off' '$paid' '$Owner'"
[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($code)) | & ssh.exe -T -o StrictHostKeyChecking=yes -o ServerAliveInterval=15 $Primary $cmd
if($LASTEXITCODE -ne 0){throw 'Revisar la salida de PHYTRI'}
