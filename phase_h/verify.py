"""Validate saved Anvil records after all three JVMs stop. Requires nbtlib."""
import sys,io,zlib
from pathlib import Path
import nbtlib
from collections import Counter

def records(folder):
    for path in folder.glob('*.mca'):
        with path.open('rb') as f:
            table=f.read(4096)
            for i in range(0,len(table),4):
                sector=int.from_bytes(table[i:i+3],'big')
                if sector==0:continue
                f.seek(4096*sector)
                size=int.from_bytes(f.read(4),'big')
                if f.read(1)!=b'\x02':raise ValueError('Expected internal zlib record')
                yield nbtlib.File.parse(io.BytesIO(zlib.decompress(f.read(size-1))))

def verify(root):
    pigs=[]
    items=Counter()
    drops=0
    for i in range(3):
        world=root/str(i)/'world'
        for chunk in records(world/'entities'):
            for e in chunk.get('Entities',[]):
                uid=list(map(int,e['UUID']))
                if uid[:3]==[0,90001,0]:
                    pigs.append((uid[-1],i,int(e['Age'])))
                if str(e['id'])=='minecraft:item':drops+=1
        for chunk in records(world/'region'):
            for b in chunk.get('block_entities',[]):
                for item in b.get('Items',[]):
                    items[str(item['id'])]+=int(item.get('count',1))
    print('pigs',sorted(pigs),'drops',drops,'items',items)
    if sorted(pigs)!=[(19,0,-16000+275),(20,1,-16000+275),(21,2,-16000+275),(25,2,-3993)] or drops or items!=Counter({'minecraft:diamond':39,'minecraft:iron_ingot':3,'minecraft:coal':3,'minecraft:iron_ore':21}):
        raise RuntimeError('persistence mismatch')
if __name__=='__main__':verify(Path(sys.argv[1]))
