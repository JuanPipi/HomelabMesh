"""Single-coordinator, stop-the-world transfers. A lost node never grants ownership."""
import sqlite3,json,hashlib,math,fcntl
from pathlib import Path

def region(x,z):
    return math.floor(x/64), math.floor(z/64)

def choose(owner,loads,players=(),margin=8):
    if owner in players or not loads or owner not in loads:
        return owner
    if any(not math.isfinite(t) or t<0 for t in loads.values()):
        raise ValueError("invalid timing")
    dest=min(loads,key=loads.get)
    return dest if loads[dest]<40 and loads[owner]-loads[dest]>=margin else owner

def check(ok,message):
    if not ok:raise RuntimeError(message)

def signature(obs):
    return tuple(obs[k] for k in ('uuid','age','chest','furnace','pos','blocks'))

class Authority:
    def __init__(self,folder,nodes):
        self.nodes=nodes
        self.guard=(Path(folder)/'coordinator.lock').open('a')
        try:fcntl.flock(self.guard,fcntl.LOCK_EX|fcntl.LOCK_NB)
        except OSError:
            self.guard.close()
            raise
        self.db=sqlite3.connect(Path(folder)/'authority.sqlite')
        self.db.execute('PRAGMA synchronous=FULL')
        self.db.execute('CREATE TABLE IF NOT EXISTS regions (r INTEGER PRIMARY KEY, owner INTEGER, epoch INTEGER, phase TEXT, dest INTEGER, payload TEXT, digest TEXT)')
    def close(self):
        self.db.close()
        self.guard.close()
    def row(self,r):
        return self.db.execute('SELECT owner,epoch,phase,dest,payload,digest FROM regions WHERE r=?',(r,)).fetchone()
    def register(self,r,i):
        self.nodes[i].call('read',r,1)
        for j,n in enumerate(self.nodes):
            if j!=i:n.call('absent',r)
        with self.db:self.db.execute("INSERT INTO regions VALUES(?,?,1,'active',NULL,NULL,NULL)",(r,i))
    def advance(self,ticks):
        from nodes import parallel
        check(self.db.execute("SELECT count(*) FROM regions WHERE phase!='active'").fetchone()[0]==0,'frozen: incomplete handoff')
        with self.db:self.db.execute("UPDATE regions SET phase='stepping'")
        result=parallel(self.nodes,lambda node:node.call('step',ticks=ticks))
        with self.db:self.db.execute("UPDATE regions SET phase='active'")
        return result
    def move(self,r,dest,cut=None):
        owner,epoch,phase,*_=self.row(r)
        check(phase=='active' and 0<=dest<len(self.nodes) and dest!=owner,'invalid transition')
        src=self.nodes[owner]
        obs=src.call('read',r,epoch)
        self.nodes[dest].call('absent',r)
        data=json.dumps(obs,sort_keys=True)
        with self.db:
            self.db.execute("UPDATE regions SET phase='releasing',dest=?,payload=?,digest=? WHERE r=?",
                (dest,data,hashlib.sha256(data.encode()).hexdigest(),r))
        src.call('release',r,epoch,state=obs['state'])
        src.call('absent',r)
        with self.db:self.db.execute("UPDATE regions SET phase='detached' WHERE r=?",(r,))
        if cut=='detached':return
        return self.resume(r,cut)
    def resume(self,r,cut=None):
        owner,epoch,phase,dest,data,digest=self.row(r)
        check(phase in ('detached','installing'),'ambiguous state: hold all ticks')
        check(hashlib.sha256(data.encode()).hexdigest()==digest,'bad checkpoint')
        obs=json.loads(data)
        target=self.nodes[dest]
        for i,n in enumerate(self.nodes):
            if i!=dest:n.call('absent',r)
        if phase=='detached':
            target.call('absent',r)
            with self.db:self.db.execute("UPDATE regions SET phase='installing' WHERE r=?",(r,))
            target.call('install',r,epoch+1,state=obs['state'])
            if cut=='installed':return
        # Lost ACK: inspect the receiver, never blindly replay an install.
        after=target.call('read',r,epoch+1)
        check(signature(obs)==signature(after),'state mismatch')
        with self.db:
            self.db.execute("UPDATE regions SET phase='active',owner=?,epoch=epoch+1,dest=NULL WHERE r=?",(dest,r))
        return after
    def cross(self,r):
        src,epoch,phase,*_=self.row(r)
        check(phase=='active','source paused')
        before=self.nodes[src].call('walk-read',r,epoch)
        to,z=region(before['x'],before['z'])
        check((r,to,z)==(0,1,0),'outside crossing fixture')
        dst,new_epoch,status,*_=self.row(to)
        check(src!=dst and status=='active','destination paused')
        for i,node in enumerate(self.nodes):
            if i!=src:node.call('walk-empty')
        with self.db:
            self.db.execute("CREATE TABLE IF NOT EXISTS crossing (entity TEXT PRIMARY KEY, payload TEXT, src INTEGER, dst INTEGER, committed INTEGER)")
            self.db.execute("INSERT INTO crossing VALUES(?,?,?,?,0)",(before['uuid'],before['state'],src,dst))
            self.db.execute("UPDATE regions SET phase='crossing' WHERE r IN (?,?)",(r,to))
        self.nodes[src].call('walk-release',r,epoch,state=before['state'])
        self.nodes[src].call('walk-empty')
        after=self.nodes[dst].call('walk-accept',to,new_epoch,state=before['state'])
        for k in ('uuid','age','x','z','motion'):check(before[k]==after[k],'walker mismatch '+k)
        for i,node in enumerate(self.nodes):
            if i!=dst:node.call('walk-empty')
        with self.db:
            self.db.execute("UPDATE crossing SET committed=1 WHERE entity=?",(after['uuid'],))
            self.db.execute("UPDATE regions SET phase='active' WHERE r IN (?,?)",(r,to))
        return after

    def rebalance(self,loads,player_positions=(),radius=64):
        """Suggest at most one migration per sample window, using registered regions."""
        check(set(loads)==set(range(len(self.nodes))) and radius>=0,'incomplete samples')
        rows=self.db.execute("SELECT r,owner,phase FROM regions ORDER BY r").fetchall()
        check(all(phase=='active' for _,_,phase in rows),'transfer in progress')
        for r,owner,_ in sorted(rows,key=lambda row:-loads[row[1]]):
            if any(64*r-radius<=x<64*(r+1)+radius and -radius<=z<64+radius
                   for x,z in player_positions):
                continue
            dest=choose(owner,loads)
            if dest!=owner:return r,dest
        return None
