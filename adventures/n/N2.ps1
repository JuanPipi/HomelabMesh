param([string]$Primary,[ValidatePattern('^[a-zA-Z0-9_]{1,16}$')][string]$Player,[switch]$Restore,[switch]$WithDH)
$ErrorActionPreference='Stop'
$game=Join-Path $env:APPDATA '.minecraft'
$mods=Join-Path $game 'mods'
$hash='8aa2776478dbd6b1a7c549efb09f2ced757dc22acdbc11a3893e7a402b2860d3'
if(!$Restore -and (!$Player -or $Primary -cnotmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z')){throw 'Check Primary and Player'}
$match=@(Get-ChildItem -LiteralPath $mods -File -Force | Where-Object {
 $_.Name -match '\.jar(\.off-n2)?$' -and $_.Length -eq 30175105 -and (Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash -eq $hash
})
if($match.Count -ne 1){throw 'Expected one verified DH 3.4.1 jar. No change.'}
$source=$match[0].FullName
$jar=$source -replace '\.off-n2$',''
$dest=if($Restore -or $WithDH){$jar}else{"$jar.off-n2"}
if($source -ne $dest){
 if(Get-Process -Name javaw -ErrorAction SilentlyContinue){throw 'Close Minecraft first. javaw is running.'}
 [IO.File]::Move($source,$dest)
}
Write-Host "Client: $dest"
if($Restore){return}
$log=Join-Path $game 'logs/latest.log'
if(Test-Path -LiteralPath $log){
 Write-Host 'Previous log:'
 Select-String -LiteralPath $log -Pattern 'Level init received for|Distant Horizons, Version|Started DHLevel|DH-.*ERROR' | Select-Object -Last 4 | ForEach-Object {$_.Line}
}
$begin=Get-Date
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
def snapshot():
    parent=unit('homelab-adventures','MainPID')
    tasks={}
    try:
        if not parent.isdigit() or int(parent)<1:return time.monotonic(),tasks
        for pid in sp.run(['ps','--ppid',parent,'-o','pid='],capture_output=True,text=True).stdout.split():
            root=P('/proc',pid)
            if (root/'comm').read_text().strip()!='java':continue
            for stat in (root/'task').glob('*/stat'):
                try:
                    line=stat.read_text()
                    name=line.split('(',1)[1].rsplit(')',1)[0]
                    fields=line.rsplit(')',1)[1].split()
                    tasks[stat.parent.name]=(name,int(fields[11])+int(fields[12]))
                except (OSError,IndexError):pass
    except OSError:pass
    return time.monotonic(),tasks
def cpu(prev):
    now,tasks=snapshot()
    if not tasks:return 'sin datos CPU'
    groups={}
    for key,(name,val) in tasks.items():
        if key not in prev[1]:continue
        group=next((g for g in ['Server thread','DH-','c2me','GC Thread','C1 Compiler','C2 Compiler','Worker-Main','Netty','G1 '] if name.startswith(g)),name)
        groups[group]=groups.get(group,0)+max(0,val-prev[1][key][1])*100/os.sysconf('SC_CLK_TCK')/(now-prev[0])
    return 'CPU% '+', '.join('%s %.1f'%(g,groups[g]) for g in sorted(groups,key=groups.get,reverse=True)[:5])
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
        print('ENTRA POR LAN. Quedate quieto los dos minutos, hasta el resumen.')
        for i in range(300):
            if count()>0:break
            time.sleep(3)
        else:raise SystemExit('Sin jugador')
        for i in range(12):
            if i==6:print('Segui quieto un minuto mas.')
            prev=snapshot()
            time.sleep(9)
            print(cpu(prev))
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
if((Test-Path -LiteralPath $log) -and (Get-Item -LiteralPath $log).LastWriteTime -gt $begin){
 $hits=Select-String -LiteralPath $log -Pattern 'Level init received for|Distant Horizons, Version|Started DHLevel|DH-.*ERROR'
 if($hits){$hits | Select-Object -Last 4 | ForEach-Object {$_.Line}}else{Write-Host 'Current log: DH not detected'}
}else{Write-Warning 'No fresh .minecraft log. Check launcher profile.'}
if($code){throw 'Prueba incompleta. Revisa la salida anterior.'}
