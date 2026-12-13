"""Reproducible test. All worlds are new, local, disposable and closed to players."""
import argparse,json,os,time
from pathlib import Path
from nodes import Node,parallel
from authority import Authority,check

def rejected(fn,text):
    try:fn()
    except RuntimeError as e:
        if text not in str(e):raise
    else:raise RuntimeError('expected rejection: '+text)

def exercise(nodes,root):
    events=[]
    def log(event,**data):
        line=dict(event=event,**data)
        events.append(line)
        print(json.dumps(line),flush=True)
    a=Authority(root,nodes)
    try:
        a.advance(30)
        parallel(nodes,lambda n:[n.call('build',r) for r in (-1,0,1)])
        rigs={}
        for i,n in enumerate(nodes):
            r=i-1
            rigs[r]=n.call('seed',r,1)
            a.register(r,i)
        log('seed',ids=[d['uuid'] for d in rigs.values()])
        a.advance(60)
        for i,n in enumerate(nodes):
            r=i-1
            before=n.call('read',r,1)
            check(before['age']==-15940 and 'CookTime:60s' in before['furnace'],'unexpected source tick')
            check(n.call('lamp',r,1)['lit']=='true','source lamp')
            check('count:'+str(13+r)+',' in before['chest'],'chest')
            dest=(i+1)%3
            cut=(None,'detached','installed')[i]
            start=time.monotonic()
            after=a.move(r,dest,cut)
            if cut:
                a.close()
                a=Authority(root,nodes)
                rejected(lambda:a.advance(1),'incomplete handoff')
                after=a.resume(r)
            rejected(lambda:n.call('read',r,1),'not owner')
            rejected(lambda:n.call('install',r,1,state=before['state']),'stale grant')
            rejected(lambda:nodes[dest].call('install',r,2,state=before['state']),'stale grant')
            check(nodes[dest].call('lamp',r,2)['lit']=='true','lamp transfer')
            log('handoff',region=r,src=i,dst=dest,reopen=cut,age=after['age'],seconds=round(time.monotonic()-start,3))
        a.advance(160)
        for r in rigs:
            n=nodes[(r+2)%3]
            d=n.call('read',r,2)
            check(d['age']==-15780 and d['uuid']==rigs[r]['uuid'],'entity age or UUID')
            check(d['chest']==rigs[r]['chest'],'inventory')
            check('CookTime:20s' in d['furnace'] and 'count:1,id:"minecraft:iron_ingot"' in d['furnace'],'recipe')
            check(n.call('lamp',r,2)['lit']=='true','lamp after transfer')
            n.call('off',r,2)
            log('continued',region=r,age=d['age'],diamonds=13+r,ingots=1,position=d['pos'])
        a.advance(8)
        for r in rigs:
            n=nodes[(r+2)%3]
            check(n.call('lamp',r,2)['lit']=='false','delayed lamp off')
            n.call('on',r,2)
            check(n.call('lamp',r,2)['lit']=='true','lamp on')
        log('redstone',off_on=3)
        for lap in range(2):
            for r in rigs:
                i=(r+2+lap)%3
                a.move(r,(i+1)%3)
            a.advance(20)
        for i,n in enumerate(nodes):
            r=i-1
            d=n.call('read',r,4)
            check(d['uuid']==rigs[r]['uuid'] and d['age']==-15732,'final entity')
            check('CookTime:68s' in d['furnace'] and d['chest']==rigs[r]['chest'],'final inventory')
            for other in nodes:
                if other!=n:other.call('absent',r)
        start=nodes[1].call('walk-start',0,4)
        a.advance(2)
        moved=a.cross(0)
        rejected(lambda:nodes[2].call('walk-accept',1,4,state=moved['state']),'duplicate walker')
        a.advance(5)
        end=nodes[2].call('walk-read',1,4)
        check(start['x']<64<=moved['x']<end['x'] and end['age']==start['age']+7,'walker progress')
        log('crossing',start=start['x'],transfer=moved['x'],end=end['x'],uuid=end['uuid'],age=end['age'])
        log('passed',moves=9,logical_ticks=275,stale_requests_denied=9,duplicate_crossings_denied=1)
        return events
    finally:a.close()

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--accept-eula',action='store_true')
    parser.add_argument('--assets',type=Path,required=True)
    parser.add_argument('--jar',type=Path,required=True)
    parser.add_argument('--output',type=Path,required=True)
    args=parser.parse_args()
    if not args.accept_eula or os.geteuid()==0:parser.error('Read https://aka.ms/MinecraftEULA and use an unprivileged account')
    os.umask(0o077)
    args.output.mkdir()
    nodes=[]
    try:
        for i in range(3):nodes.append(Node(args.output,i,args.assets,args.jar))
        parallel(nodes,lambda n:n.ready())
        events=exercise(nodes,args.output)
    finally:
        if nodes:parallel(nodes,lambda n:n.stop())
    (args.output/'result.json').write_text(json.dumps(events,indent=2))

if __name__=='__main__':main()
