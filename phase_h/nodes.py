import json,os,subprocess,threading,time,shutil,hashlib
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor

class Node:
    def __init__(self,root,i,assets,jar):
        self.path=root/str(i)
        self.path.mkdir()
        self.seq=0
        pins=json.loads((Path(__file__).parent.parent/'lan/assets.json').read_text())
        for f,(url,sha) in pins.items():
            if not f.endswith('.jar') or (f.startswith('mods/') and f!='mods/api.jar'):continue
            source=assets/f
            if not source.exists():
                source.parent.mkdir(parents=True,exist_ok=True)
                subprocess.run(['curl','--proto','=https','--proto-redir','=https','-fsSL',url,'-o',str(source)],check=True)
            if hashlib.sha256(source.read_bytes()).hexdigest()!=sha:raise ValueError(f)
            dest=self.path/f
            dest.parent.mkdir(exist_ok=True)
            shutil.copyfile(source,dest)
        shutil.copyfile(jar,self.path/'mods/lab.jar')
        for f,body in {'.lab':'H','eula.txt':'eula=true','fabric-server-launcher.properties':'serverJar=server.jar',
            'server.properties':'server-ip=127.0.0.1\nserver-port=0\nwhite-list=true\nenforce-whitelist=true\nonline-mode=true\nmax-players=1\nlevel-type=minecraft:flat\ngenerator-settings={"layers":[{"block":"minecraft:bedrock","height":1},{"block":"minecraft:grass_block","height":2}],"biome":"minecraft:plains"}\nlevel-seed=20261213\nview-distance=3\nsimulation-distance=3\ngenerate-structures=false\nenable-rcon=false\nenable-query=false'}.items():
            (self.path/f).write_text(body+'\n')
        self.proc=subprocess.Popen(['java','-Xmx1450M','-XX:ActiveProcessorCount=2','-cp','*','net.fabricmc.loader.impl.launch.server.FabricServerLauncher','nogui'],cwd=self.path,env=dict(os.environ,MESH_H='PHASE_H_DISPOSABLE'),stdin=subprocess.PIPE,stdout=(self.path/'run.log').open('w'),stderr=subprocess.STDOUT,text=True)
    def wait(self,func,seconds):
        deadline=time.monotonic()+seconds
        while not func():
            if self.proc.poll()!=None or time.monotonic()>deadline:raise RuntimeError(f'Check {self.path}/run.log')
            time.sleep(.015)
    def ready(self):
        self.wait(lambda:'Done (' in (self.path/'run.log').read_text(errors='replace'),240)
        return self.call('init')
    def call(self,op,region=0,epoch=0,**rest):
        self.seq+=1
        q=dict(op=op,seq=self.seq,region=region,epoch=epoch,**rest)
        tmp=self.path/'in.tmp'
        tmp.write_text(json.dumps(q))
        tmp.replace(self.path/'request.json')
        out=self.path/'response.json'
        self.wait(out.exists,60)
        r=json.loads(out.read_text())
        out.unlink()
        if r['seq']!=self.seq or 'error' in r:raise RuntimeError(str(r))
        return r
    def stop(self):
        if self.proc.poll()==None:
            self.proc.stdin.write('stop\n')
            self.proc.stdin.flush()
            if self.proc.wait(timeout=100)!=0:raise RuntimeError("failed to stop cleanly")

def parallel(nodes,fn):
    with ThreadPoolExecutor(len(nodes)) as pool:return list(pool.map(fn,nodes))
