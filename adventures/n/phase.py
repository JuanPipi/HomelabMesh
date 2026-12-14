import os, sys, time, json, tomllib, re, hashlib, shutil, fcntl, urllib.request, subprocess as sp, statistics
from pathlib import Path as P
HERE=P(__file__).resolve().parent
JM=P.home()/'.local/share/adventures-jm'
ROOT=P.home()/'homelab-adventures-g'
UNIT='homelab-adventures.service'
AUTO='adventures-progress.service'
JAR=P('mods/distanthorizons.jar')
CFG=P('config/DistantHorizons.toml')
PROP=P('server.properties')
MARK=P('phase-n.json')
URL='https://cdn.modrinth.com/data/uCdwusMi/versions/BoqqUsRP/DistantHorizons-3.4.1-1.21.1-fabric-neoforge.jar'
SHA='8aa2776478dbd6b1a7c549efb09f2ced757dc22acdbc11a3893e7a402b2860d3'
def check(ok,msg):
    if not ok:raise RuntimeError(msg)
def sha(p):
    with p.open('rb') as f:return hashlib.file_digest(f,'sha256').hexdigest()
def put(p,data):
    tmp=p.with_name(p.name+'.phase-n-'+os.urandom(6).hex())
    with tmp.open('xb') as f:f.write(data)
    tmp.replace(p)
def sysctl(*args):
    sp.run(['systemctl','--user',*args],check=True)
def active(unit):
    return sp.run(['systemctl','--user','is-active','--quiet',unit]).returncode==0
def verify_cfg():
    got=tomllib.loads(CFG.read_text())
    def subset(w,g):
        return all(k in g and (subset(v,g[k]) if isinstance(v,dict) else v==g[k]) for k,v in w.items())
    check(subset(tomllib.loads((HERE/'server.toml').read_text()),got),'DH settings changed')
def loaded():
    return 'Started DhServerLevel for [Wrapped{ServerLevel[world]@minecraft:overworld}]' in b.LOG.read_text(errors='replace')
def wait_ready(dh):
    for i in range(210):
        if b.ready() and active(UNIT):
            try:n=count()
            except Exception:pass
            else:
                if dh:
                    check(loaded(),'DH Overworld initialization missing')
                    verify_cfg()
                print('G1 ready, players',n,'DH',loaded(),flush=True)
                return
        if i>3 and not active(UNIT):break
        time.sleep(3)
    raise RuntimeError('G1 startup failed. Check journalctl --user -u homelab-adventures')
def report():
    print('players',count(),'DH loaded',loaded(),'progress service',active(AUTO))
    print('view/simulation/entity %',*[b.fields(PROP)[k] for k in ('view-distance','simulation-distance','entity-broadcast-range-percentage')])
    print('Chunky saved task',j.task(),'state',j.STATE.read_text() if j.STATE.exists() else 'no events')
    print('eligible now',j.idle(count),'free GiB',round(shutil.disk_usage('.').free/2**30,1))
    try:print('plan',j.plan())
    except SystemExit as ex:print(str(ex))
    if MARK.exists():verify_cfg()
    for p in P('world').rglob('DistantHorizons.sqlite'):print(p,p.stat().st_size)
    sp.run(['python3','control.py','status'],check=True)
    time.sleep(4)
    print('\n'.join([s for s in b.LOG.read_text(errors='replace').splitlines() if '[Chunky]' in s or 'Average time' in s or 'Percentiles:' in s][-6:]))
def sample():
    print('Join and explore for 2 minutes. Waiting up to 10 minutes.',flush=True)
    for _ in range(200):
        if count()>0:break
        time.sleep(3)
    else:raise RuntimeError('No player joined')
    rows=[]
    with b.LOG.open(errors='replace') as log:
        log.seek(0,2)
        for i in range(12):
            if count()==0:break
            sp.run(['python3','control.py','status'],check=True)
            time.sleep(10)
            s=log.read()
            a=re.findall(r'Average time per tick: ([0-9.]+)ms',s)
            p=re.findall(r'P95: ([0-9.]+)ms P99: ([0-9.]+)ms',s)
            if not a or not p:continue
            row=[float(a[-1]),*map(float,p[-1]),s.count("Can't keep up!"),'Task running for' in s]
            print('mean/P95/P99 ms, warnings, Chunky',row,flush=True)
            rows.append(row)
    check(rows,'No tick samples')
    out=dict(samples=rows,median_mean=statistics.median(x[0] for x in rows),worst_p95=max(x[1] for x in rows),warnings=sum(x[3] for x in rows))
    print(out)
    print('Check load' if out['worst_p95']>50 or out['warnings'] or any(r[4] for r in rows) else 'No alert in sampled intervals')
    put(P('phase-n-sample-'+str(time.time_ns())+'.json'),json.dumps(out).encode())
def empty():
    check(active(UNIT) and b.ready() and count()==0,'Leave the server first. G1 must be running and empty.')
def backup():
    folder=P('backups')/('N-'+str(time.time_ns()))
    folder.mkdir(parents=True,mode=0o700)
    files=['world','config','server.properties','whitelist.json','ops.json','server.lock','control.py']
    archive=folder/'offline.tar'
    sp.run(['tar','-cf',archive,*files],check=True)
    sp.run(['tar','-df',archive],check=True)
    digest=sha(archive)
    (folder/'sha256.txt').write_text(digest+'  offline.tar\n')
    print('Verified offline backup',archive,digest,flush=True)
    return folder
def tune(data,v):
    result,n=re.subn(rb'(?m)^entity-broadcast-range-percentage=[0-9]+$',b'entity-broadcast-range-percentage='+str(v).encode(),data)
    check(n==1,'Unexpected entity configuration')
    return result
def prepare(undo):
    check(sha(P('server.lock'))=='3df3873cc08fa6cfa02cf56661349d84b738442b4ef3994830925f8b69e6aaf6','Expected G1 lock')
    check(sha(P('control.py'))=='54ea1453f7923ecdb6c4a2cc3a7e59182ca4b216098e6f91c8beb8054d8567b7','Expected G1 controller')
    pins=json.loads(P('server.lock').read_text())
    if undo:pins[str(JAR)]=[URL,SHA]
    check(set(pins)=={str(p) for p in [*P('.').glob('*.jar'),*P('mods').glob('*.jar')]},'Different JAR set')
    for name,(_,h) in pins.items():
        check(not P(name).is_symlink() and sha(P(name))==h,'Changed JAR '+name)
    props=b.fields(PROP)
    for k,v in {'online-mode':'true','white-list':'true','level-name':'world','view-distance':'8','simulation-distance':'4','entity-broadcast-range-percentage':'85' if undo else '100'}.items():
        check(props.get(k)==v,'Unexpected '+k)
    check(P('world/level.dat').is_file() and not any(p.is_symlink() for p in [JAR,CFG,PROP,MARK,P('mods'),P('world'),P('config'),P('backups')]),'Check installation paths')
    check(shutil.disk_usage('.').free>25*2**30+int(sp.check_output(['du','-sb','-c','world','config']).splitlines()[-1].split()[0])*2,'Insufficient backup space')
    if undo:
        verify_cfg()
        return
    check(not CFG.exists(),'Existing DH configuration preserved')
    with urllib.request.urlopen(URL,timeout=90) as f:data=f.read(30175106)
    check(hashlib.sha256(data).hexdigest()==SHA,'Modrinth download failed integrity check')
    return data
def change(undo):
    if MARK.exists()!=undo:
        if not undo and loaded() and sha(JAR)==SHA:
            verify_cfg()
            print('Already installed')
            return
        raise RuntimeError('Unexpected installation state')
    terrain=JM/'terrain.py'
    orig=HERE/'terrain-jm.py'
    updated=HERE/'terrain.py'
    check(sha(terrain)==sha(updated if undo else orig),'Unexpected JM version')
    empty()
    data=prepare(undo)
    was=active(AUTO)
    if not was:print('Progression was inactive, preserving it')
    empty()
    if was:sysctl('stop',AUTO)
    try:
        empty()
        if not undo and was:
            try:
                r,resume=j.task()
                if not resume and not (j.STATE.exists() and json.loads(j.STATE.read_text())['mode']=='hold'):
                    j.t.area=lambda radius:(2*((radius+15)//16)+1)**2
                    if j.plan()[1] in ('start','done'):j.record(r,'done')
            except SystemExit as err:
                print('Progress check:',str(err))
        empty()
        sysctl('stop',UNIT)
        try:
            with open('service.lock','a') as lock:
                fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
                check(not P('ready').exists(),'Shutdown incomplete')
                folder=backup()
                old=PROP.read_bytes()
                prev={p:p.read_bytes() if p.exists() else None for p in [CFG,MARK,JAR]}
            try:
                if undo:
                    for p in prev:p.replace(folder/p.name)
                else:
                    put(CFG,(HERE/'server.toml').read_bytes())
                    put(JAR,data)
                    put(MARK,json.dumps(dict(backup=str(folder),sha=SHA)).encode())
                put(terrain,(orig if undo else updated).read_bytes())
                put(PROP,tune(old,100 if undo else 85))
                sysctl('start',UNIT)
                wait_ready(not undo)
            except BaseException:
                if active(UNIT) and b.ready() and count()!=0:
                    raise RuntimeError('Player joined during validation. Kept server online. Recheck status.')
                sysctl('stop',UNIT)
                put(terrain,(updated if undo else orig).read_bytes())
                put(PROP,old)
                for p,v in prev.items():
                    if v is None:p.unlink(missing_ok=True)
                    else:put(p,v)
                print('Restored previous mod and settings. World preserved.')
                raise
        finally:
            if not active(UNIT):sysctl('start',UNIT)
    finally:
        if was:sysctl('start',AUTO)
def main(action):
    global b,j,count
    os.umask(0o077)
    os.chdir(ROOT)
    sys.path.insert(0,str(JM))
    import progress as j
    b=j.b
    count=b.setup()
    guard=open(P.home()/'.adventures-deploy.lock','a')
    other=open('backup.lock','a')
    for lock in (guard,other):fcntl.flock(lock,fcntl.LOCK_EX|fcntl.LOCK_NB)
    if action=='Sample':return sample()
    if action in ('Install','Undo'):change(action=='Undo')
    import importlib
    importlib.reload(j.t)
    report()
if __name__=='__main__':main(sys.argv[1])
