"""G1 read-only sizing. Count occupied Anvil slots and inspect a bounded sample."""
from pathlib import Path
import json,math,re,shutil,statistics,zlib,random,struct,sys
G=1024**3
RADII=(512,1000,3000,5000,10000)
def area(r):return (2*math.ceil(r/16)+1)**2
def measure(root=Path('.')):
    rng=random.Random(1211)
    sample=[]
    slots=0
    total=0
    for p in sorted((root/'world').rglob('*')):
        if not p.is_file() or p.is_symlink():continue
        total+=p.stat().st_blocks*512
        if p.parent!=root/'world/region' or p.suffix!='.mca':continue
        with p.open('rb') as f:
            header=f.read(4096)
        if not header:continue
        if len(header)!=4096:raise ValueError('short region header')
        for (record,) in struct.iter_unpack('>I',header):
            if record>>8<2:continue
            slots+=1
            j=slots-1 if slots<=1024 else rng.randrange(slots)
            item=(p,record>>8,record&255)
            if slots<=1024:sample.append(item)
            elif j<len(sample):sample[j]=item
    sizes=[]
    for p,offset,sectors in sorted(sample):
        with p.open('rb') as f:
            f.seek(4096*offset)
            length=int.from_bytes(f.read(4),'big')
            if not 1<length<=sectors*4096-4 or f.read(1)!=b'\x02':continue
            try:raw=zlib.decompressobj().decompress(f.read(length-1),8388608)
            except zlib.error:continue
            if b'\x08\0\x06Status\0\x0eminecraft:full' in raw:sizes.append(sectors*4096)
    free=shutil.disk_usage(root).free
    full_est=int(slots*len(sizes)/max(1,len(sample)))
    budget=max(131072,math.ceil(total*1.6/max(1,full_est)))
    return dict(world_bytes=total,slots=slots,sample=len(sample),sample_full=len(sizes),
        median_full_sector_bytes=statistics.median(sizes) if sizes else None,
        free_gib=round(free/G,2),budget_bytes=budget,projections={r:dict(chunks=area(r),
        total_gib=round(area(r)*budget/G,2),allowed=len(sizes)>=100 and free>25*G+area(r)*budget) for r in RADII})
def rates(path):
    found=[]
    with path.open('rb') as stream:
        stream.seek(max(0,path.stat().st_size-524288))
        for line in stream:
            if b'[Chunky]' in line:
                m=re.search(rb'Rate: ([0-9.]+) cps',line)
                if m:found.append(float(m[1]))
    return statistics.median(found[-60:]) if found else None
if __name__=='__main__':
    root=Path(sys.argv[1] if len(sys.argv)>1 else '.')
    res=measure(root)
    res['recent_chunky_cps']=rates(root/'logs/latest.log')
    print(json.dumps(res,indent=2))
