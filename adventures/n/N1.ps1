param([Parameter(Mandatory)][string]$Primary,[Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_]{1,16}$')][string]$Player)
$ErrorActionPreference='Stop'
if($Primary -cnotmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z'){throw 'Invalid endpoint'}
$probe=@'
import os,re,sys,time,statistics,subprocess as sp,runpy
from pathlib import Path as P
os.chdir(P.home()/'homelab-adventures-g')
sys.path.insert(0,str(P.home()/'.local/share/adventures-jm'))
import base
count=base.setup()
send=runpy.run_path('control.py')['send']
def unit(name,key):
    return sp.check_output(['systemctl','--user','show',name,'-p',key,'--value'],text=True).strip()
def guard():
    if unit('adventures-progress','ActiveState')!='inactive':raise SystemExit('adventures-progress no esta inactivo. Prueba cancelada.')
    return unit('homelab-adventures','InvocationID')
def main():
    uid=guard()
    print('Esperando G1, hasta 10 min. No entres todavia.')
    for i in range(120):
        if guard()!=uid:raise SystemExit('Se reinicio Minecraft durante el arranque')
        if base.ready():
            try:n=count()
            except Exception:pass
            else:break
        if i%6==0:print('Arranque',5*i,'s',unit('homelab-adventures','ActiveState'))
        time.sleep(5)
    else:raise SystemExit('Timeout esperando G1')
    if n:raise SystemExit('Empezar sin jugadores')
    rows=[]
    with base.LOG.open(errors='replace') as log:
        log.seek(0,2)
        def query(label,pos=False):
            if guard()!=uid or not base.ready():raise SystemExit('Servidor reiniciado')
            send('tick query\nchunky progress'+('\ndata get entity PLAYERNAME Pos' if pos else ''))
            s=''
            for _ in range(20):
                time.sleep(.5)
                s+=log.read()
                if 'Task running for' in s:raise SystemExit('Chunky sigue activo, detener prueba')
                if 'No tasks running' in s and 'P95:' in s and (not pos or 'entity data:' in s):break
            a=re.search(r'Average time per tick: ([0-9.]+)ms',s)
            p=re.search(r'P95: ([0-9.]+)ms P99: ([0-9.]+)ms',s)
            xyz=re.search(r'entity data: \[([^\]]+)\]',s)
            if not a or not p or 'No tasks running' not in s:raise SystemExit('Sin respuesta completa de G1 o Chunky')
            row=[float(a[1]),float(p[1]),float(p[2])]
            print(label,'media/P95/P99 ms',row,'avisos',s.count("Can't keep up!"),'carga',round(os.getloadavg()[0],2), 'XYZ '+xyz[1] if xyz else '')
            return row
        for i in range(3):
            time.sleep(5)
            if count():raise SystemExit('Jugador durante la referencia')
            query('Vacio')
        print('ENTRA POR LAN. Quedate quieto 60 s. Espera el aviso para caminar.')
        for i in range(200):
            if count()>0:break
            time.sleep(3)
        else:raise SystemExit('Sin jugador')
        for i in range(12):
            if i==6:print('CAMINA solo si estas en zona conocida (X y Z entre -320 y 320). Si no, segui quieto.')
            time.sleep(9)
            if count()==0:print('Jugador desconectado');break
            rows.append(query('Jugador '+str(i+1),True))
        for label,group in [('Primera parte',rows[:6]),('Segunda parte',rows[6:])]:
            if group:print(label,'muestras',len(group),'mediana MSPT',round(statistics.median(r[0] for r in group),1),'peor P95',max(r[1] for r in group))
try:main()
finally:
    print('Reinicios',unit('homelab-adventures','NRestarts'))
    sp.run(['tail','-n','5','logs/latest.log'])
'@
[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($probe.Replace('PLAYERNAME',$Player))) | & ssh.exe -T -o StrictHostKeyChecking=yes -o ServerAliveInterval=15 $Primary 'base64 -di | python3 -I -u -'
$code=$LASTEXITCODE
$log=Join-Path $env:APPDATA '.minecraft/logs/latest.log'
if(Test-Path -LiteralPath $log){
 Select-String -LiteralPath $log -Pattern 'Level init received for|Distant Horizons, Version|Started DHLevel|DH-.*ERROR' | Select-Object -Last 6 | ForEach-Object {$_.Line}
}
if($code){throw 'Prueba incompleta. Revisa los mensajes anteriores.'}
