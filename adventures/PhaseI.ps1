[CmdletBinding()]
param([Parameter(Mandatory)][string]$Primary,[Parameter(Mandatory)][string]$Nexus,[switch]$GrowTo200)
$ErrorActionPreference='Stop'
$opts=@('-o','StrictHostKeyChecking=yes','-o','ConnectTimeout=12','-o','ServerAliveInterval=20')
foreach ($node in @($Primary,$Nexus)){
 if ($node -cnotmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z'){throw 'Expected user@192.168.x.y'}
}
$ip=$Primary.Split('@')[1]
if ($ip -eq $Nexus.Split('@')[1]){throw 'Two different hosts required'}
function Invoke-LanStep([string]$Node,[string]$ScriptText,[switch]$Admin){
 $bytes=[Text.Encoding]::UTF8.GetBytes($ScriptText.Replace("`r",''))
 $encoded=[Convert]::ToBase64String($bytes)
 $shell='/bin/bash -seuo pipefail'
 $tty='-T'
 if($Admin){$tty='-t';$shell="sudo -k $shell"}
 & ssh.exe @opts $tty $Node "echo $encoded | base64 -d | $shell"
 if($LASTEXITCODE -ne 0){throw "Stopped on $Node (SSH $LASTEXITCODE). Check the previous message."}
}
$tag=[guid]::NewGuid().ToString('N')
$name="world-$tag.tar.gz"
$dest="adventures-backups/$tag"
$local=Join-Path $env:TEMP $name
if(Test-Path -LiteralPath $local){throw 'Temporary path occupied'}
Write-Host '1/4 Checking destination and creating a private backup folder'
$check=@'
umask 077
test "$(findmnt -no SOURCE /)" = /dev/sda2
test "$(findmnt -no FSTYPE /)" = ext4
test ! -L adventures-backups
mkdir -p adventures-backups
df -h .
test "$(df -B1 --output=avail . | tail -1)" -gt 17179869184
mkdir adventures-backups/TAG
'@
Invoke-LanStep $Nexus ($check.Replace('TAG',$tag))
Write-Host '2/4 Checking players. Minecraft will restart after the offline backup.'
$backup=@'
umask 077
cd "$HOME/homelab-adventures-g"
test "$(findmnt -no FSTYPE /)" = ext4
test "$(readlink -f "$(findmnt -no SOURCE /)")" = "$(readlink -f /dev/ubuntu-vg/ubuntu-lv)"
test "$(stat -c %d .)" = "$(stat -c %d /)"
test -s world/level.dat
test ! -L backups
mkdir -p backups
exec 9>backup.lock
flock -n 9
u=homelab-adventures.service
systemctl --user is-active --quiet "$u"
test -f ready
game=/usr/local/sbin/homelab-game-mode.py
echo "debe936ac19abc5ffbc641b0356cd09240471571cce0671283eb821d7ff5d2c6  $game" | sha256sum -c -
files=(world config whitelist.json server.properties server.lock ops.json banned-ips.json banned-players.json)
test -z "$(find "${files[@]}" -type l -print -quit)"
need=$(du -scb "${files[@]}" | tail -1 | cut -f1)
(( $(df -B1 --output=avail . | tail -1) > need*2+6442450944 )) || { echo 'Low backup space'; exit 1; }
online() { python3 -I -c "import runpy; print(runpy.run_path('$game')['players']('LAN_IP'))"; }
for i in 1 2; do
 if [[ $(online) != 0 ]]; then echo 'Players online or server unavailable. Exit Minecraft first.'; exit 1; fi
 if [[ $i == 1 ]]; then sleep 5; fi
done
file=backups/world-TAG.tar.gz
trap 'systemctl --user start "$u"' EXIT
systemctl --user stop "$u"
test "$(systemctl --user show "$u" -p Result --value)" = success
flock -n service.lock tar -czf "$file.partial" "${files[@]}"
mv -n "$file.partial" "$file"
systemctl --user start "$u"
trap - EXIT
tar -tzf "$file" >/dev/null
tar -xOzf "$file" world/level.dat | gzip -t
sha256sum "$file"
'@
$backup=$backup.Replace('TAG',$tag).Replace('LAN_IP',$ip)
$body=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($backup.Replace("`r",'')))
$out=@(Invoke-LanStep $Primary "systemd-run --user --wait --pipe --collect /bin/bash -o pipefail -c 'echo $body | base64 -d | /bin/bash -seuo pipefail'" | ForEach-Object {Write-Host $_; $_})
if(!$out -or $out[-1] -cnotmatch '^([a-f0-9]{64})  backups/world-([a-f0-9]{32})\.tar\.gz$'){throw 'No verified backup'}
$hash=$Matches[1]
if($Matches[2] -cne $tag){throw 'Wrong archive'}
Write-Host '3/4 Verifying local and remote copies'
& scp.exe @opts "${Primary}:homelab-adventures-g/backups/$name" $local
if($LASTEXITCODE -or (Get-FileHash -LiteralPath $local).Hash -ne $hash){throw 'Local checksum failure'}
& scp.exe @opts $local "${Nexus}:$dest/$name.partial"
if($LASTEXITCODE){throw 'NEXUS transfer failed'}
$verify=@'
cd adventures-backups/TAG
f=world-TAG.tar.gz
chmod 600 "$f.partial"
echo "HASH  $f.partial" | sha256sum -c -
tar -tzf "$f.partial" >/dev/null
tar -xOzf "$f.partial" world/level.dat | gzip -t
mv -T "$f.partial" "$f"
sha256sum "$f" > SHA256SUMS
sha256sum -c SHA256SUMS
echo VERIFIED-TAG
'@
$proof=@(Invoke-LanStep $Nexus ($verify.Replace('TAG',$tag).Replace('HASH',$hash)))
if(!$proof -or $proof[-1] -cne "VERIFIED-$tag"){throw 'Missing NEXUS confirmation'}
Write-Host "Backup OK: $Nexus ~/$dest/$name SHA256 $hash"
Remove-Item -LiteralPath $local
$health=@'
cd "$HOME/homelab-adventures-g"
for i in $(seq 1 150); do
 if test -f ready && python3 -I -c "import runpy; print('Minecraft OK, online:',runpy.run_path('/usr/local/sbin/homelab-game-mode.py')['players']('LAN_IP'))" 2>/dev/null; then exit 0; fi
 sleep 5
done
echo 'Check journalctl --user -u homelab-adventures -n 30'
exit 1
'@
Write-Host 'Checking Minecraft after restart...'
Invoke-LanStep $Primary ($health.Replace('LAN_IP',$ip))
if(!$GrowTo200){Write-Host 'Backup only. LVM unchanged.';return}
Write-Host '4/4 Checking the physical disk, LVM and ext4 before growing to 200 GiB'
$grow=@'
export PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C
umask 077
cd /
exec 8>/run/homelab-grow.lock
flock -n 8
lv=/dev/ubuntu-vg/ubuntu-lv
test -b "$lv"
test "$(findmnt -no FSTYPE /)" = ext4
test "$(readlink -f "$(findmnt -no SOURCE /)")" = "$(readlink -f "$lv")"
findmnt -no OPTIONS / | grep -Eq '(^|,)rw(,|$)'
test "$(blockdev --getro "$lv")" = 0
test "$(pvs --noheadings -o vg_name /dev/sda3 | xargs)" = ubuntu-vg
test "$(vgs --noheadings -o pv_count ubuntu-vg | xargs)" = 1
test "$(lvs --noheadings -o segtype "$lv" | xargs)" = linear
test "$(lvs --noheadings -o lv_attr "$lv" | xargs | cut -c 1-5)" = '-wi-a'
smartctl -H /dev/sda
vgs ubuntu-vg
lvs "$lv"
df -h /
size=$(blockdev --getsize64 "$lv")
if [[ $size == 214748364800 ]]; then
  echo 'Already 200 GiB. No changes.'
elif [[ $size == 107374182400 ]]; then
  free=$(vgs --noheadings --units b --nosuffix -o vg_free ubuntu-vg | xargs)
  [[ "$free" =~ ^[0-9]+$ ]] && ((free>=107374182400)) || exit 1
  vgcfgbackup -f /etc/lvm/backup/homelab-TAG.vg ubuntu-vg
  lvextend --test -L 200G "$lv" </dev/null
  lvextend -L 200G "$lv" </dev/null
  resize2fs "$lv" </dev/null || { echo 'LV grown. Check ext4 before retry. Do not shrink.'; exit 1; }
else
  echo "Unexpected initial size $size. No changes."
  exit 1
fi
test "$(blockdev --getsize64 "$lv")" = 214748364800
test "$(df -B1 --output=size / | tail -1)" -gt 204010946560 || { echo 'Check ext4 size'; exit 1; }
df -h /
vgs ubuntu-vg
echo 'PHASE I OK - 200 GiB'
'@
Invoke-LanStep $Primary ($grow.Replace('TAG',$tag)) -Admin
