[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$Primary,
 [Parameter(Mandatory)][string]$Atlas,
 [Parameter(Mandatory)][string]$Nexus,
 [Parameter(Mandatory)][ValidatePattern('^[a-zA-Z0-9_]{1,16}$')][string]$Player,
 [ValidatePattern('^[0-9a-f]{16}$')][string]$StopRun,
 [switch]$AcceptEula
)
$ErrorActionPreference='Stop'
if (!$AcceptEula) {throw 'Read https://aka.ms/MinecraftEULA and use -AcceptEula only if accepted.'}
foreach ($node in @($Primary,$Atlas,$Nexus)) {
 if ($node -notmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z') {throw 'Expected user@192.168.x.y'}
 & ssh-keygen.exe -F ($node.Split('@')[1]) | Out-Null
 if ($LASTEXITCODE) {throw "Verify SSH identity for $node first"}
}
$ip=$Primary.Split('@')[1]
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
try {$mc=Invoke-RestMethod "https://api.minecraftservices.com/minecraft/profile/lookup/name/$Player"}
catch {$mc=Invoke-RestMethod "https://api.mojang.com/users/profiles/minecraft/$Player"}
if ($mc.id -notmatch '^[0-9a-f]{32}\z' -or $mc.name -ne $Player) {throw 'Minecraft profile validation failed'}
$opts=@('-o','StrictHostKeyChecking=yes','-o','ConnectTimeout=10')
if ($StopRun) {
 if ($StopRun -cnotmatch '^[a-f0-9]{16}\z') {throw 'Bad run ID'}
 foreach ($node in @($Atlas,$Nexus,$Primary)) {
  Write-Host "Closing only $StopRun on $node"
  $close="cd ~/.homelabmesh-f8 && { if test -d $StopRun; then touch $StopRun/STOP || exit 1; fi; } && flock -w 180 pilot.lock true"
  & ssh.exe @opts $node $close
  if ($LASTEXITCODE) {throw "Previous session still active on $node"}
 }
}
$dir='adventures-install-'+[guid]::NewGuid().ToString('N').Substring(0,12)
& scp.exe @opts -r $PSScriptRoot "${Primary}:$dir"
if ($LASTEXITCODE) {throw 'Upload failed'}
$cmd="cd $dir && python3 install.py $ip $Player $($mc.id) accept-eula"
& ssh.exe @opts $Primary $cmd
if ($LASTEXITCODE) {throw 'Installation failed. Check the previous message.'}
& ssh.exe @opts -t $Primary 'if ! loginctl show-user $(id -un) -p Linger | grep -qx Linger=yes; then sudo loginctl enable-linger $(id -un) || exit 1; fi; cd ~/homelab-adventures-g && for i in $(seq 1 180); do if test -f ready && systemctl --user is-active --quiet homelab-adventures; then python3 control.py status && python3 control.py pregen 512 || exit 1; exit 0; fi; sleep 5; done; journalctl --user -u homelab-adventures -n 20 --no-pager; exit 1'
if ($LASTEXITCODE) {throw 'Check systemd logs and linger before connecting'}
Write-Host "Ready. Chunky 512 requested. Import Homelab-Adventures.mrpack and connect to ${ip}:25666"
