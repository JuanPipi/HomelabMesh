param([Parameter(Mandatory)][string]$Primary)
$ErrorActionPreference='Stop'
if ($Primary -cnotmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z'){throw 'Invalid endpoint'}
$test=@'
import os,statistics,re,time,subprocess
from pathlib import Path
os.chdir(Path.home()/'homelab-adventures-g')
values=[]
with open('logs/latest.log',errors='replace') as f:
 f.seek(0,2)
 for i in range(6):
  start=time.monotonic()
  subprocess.run(['/usr/bin/python3','control.py','status'],check=True)
  time.sleep(7)
  lines=f.read()
  p=re.findall(r'There are (\d+) of a max',lines)
  avg=re.findall(r'Average time per tick: ([0-9.]+)ms',lines)
  pct=re.findall(r'P95: ([0-9.]+)ms P99: ([0-9.]+)ms',lines)
  if avg and p and pct:
   row=(p[-1],float(avg[-1]),float(pct[-1][0]),float(pct[-1][1]))
   print('players=%s mean=%.1f P95=%.1f P99=%.1f ms'%row,flush=True)
   values.append(row)
  time.sleep(max(0,10-time.monotonic()+start))
if not values:raise SystemExit('No valid samples')
print('samples',len(values),'median of means',statistics.median(r[1] for r in values),'worst sample P95',max(r[2] for r in values))
'@
[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($test)) | & ssh.exe -T -o StrictHostKeyChecking=yes $Primary 'base64 -di | python3 -u -'
if($LASTEXITCODE){throw 'Sample failed'}
