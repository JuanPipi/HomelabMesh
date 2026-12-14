[CmdletBinding()]
param([Parameter(Mandatory)][string]$Primary,[string]$Tunnel,[switch]$ReportOnly)
$ErrorActionPreference='Stop'
if($Primary -cnotmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z'){throw 'Expected user@192.168.x.y'}
$ip=$Primary.Split('@')[1]
$files=@('terrain.py','base.py','progress.py')
$dir='~/.local/share/adventures-jm'
$parts=@('set -eu','umask 077',"mkdir -p $dir","cd $dir")
foreach($name in $files){
 $bytes=[IO.File]::ReadAllBytes((Join-Path $PSScriptRoot $name))
 $encoded=[Convert]::ToBase64String($bytes)
 $hash=(Get-FileHash -LiteralPath (Join-Path $PSScriptRoot $name)).Hash.ToLower()
 $parts+="echo $encoded | base64 -d > $name.new"
 $parts+="sha256sum $name.new | grep -q ^$hash"
}
$parts+='python3 -I -m py_compile *.new'
foreach($name in $files){$parts+="mv -f $name.new $name"}
$parts+='python3 -I terrain.py ~/homelab-adventures-g'
if(!$ReportOnly){$parts+='python3 -I -u progress.py install'}
$cmd=$parts -join "`n"
[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($cmd)) | & ssh.exe -T -o StrictHostKeyChecking=yes -o ConnectTimeout=12 $Primary 'base64 -di | bash -se'
if($LASTEXITCODE){throw 'Check the PHYTRI output'}
& "$PSScriptRoot/Connect.ps1" -Server $ip -Port 25666
if($Tunnel){
 try{& "$PSScriptRoot/Connect.ps1" -Server $Tunnel}
 catch{Write-Warning "Tunnel check failed: $_"}
}
