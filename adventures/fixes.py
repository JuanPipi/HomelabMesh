from pathlib import Path
import json, zipfile
def fix(root):
    dest=root/'world/datapacks/homelab-compat'
    dest.mkdir(parents=True,exist_ok=True)
    (dest/'pack.mcmeta').write_text(json.dumps({'pack':{'pack_format':48,'description':'Homelab Adventures 1.21.1'}}))
    for name,ns in [('when-dungeons-arise','dungeons_arise'),('toms-storage','toms_storage')]:
        with zipfile.ZipFile(root/'mods'/(name+'.jar')) as z:
            for f in z.namelist():
                if not f.startswith('data/'+ns+'/advancement/') or not f.endswith('.json') or '..' in f:continue
                d=json.loads(z.read(f))
                icon=d.get('display',{}).get('icon',{})
                orphan=d.get('parent')=='dungeons_arise:find_small_prairie_house'
                if orphan:d['parent']='dungeons_arise:wda_root'
                if 'item' in icon:icon['id']=icon.pop('item')
                elif f.endswith('/unlock_redstone.json'):
                    d['criteria']['inv_changed-redstone']['conditions']['items'][0]['items']='minecraft:redstone'
                elif not orphan:continue
                (dest/f).parent.mkdir(parents=True,exist_ok=True)
                (dest/f).write_text(json.dumps(d))
if __name__=='__main__':fix(Path.cwd())
