param([Parameter(Mandatory)][string]$Primary,[Parameter(Mandatory)][string]$Nexus)
$ErrorActionPreference='Stop'
foreach ($node in @($Primary,$Nexus)) {if ($node -notmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z') {throw 'Invalid node'}}
$opts=@('-o','StrictHostKeyChecking=yes')
$line=(& ssh.exe @opts $Primary 'bash ~/homelab-adventures-g/backup.sh' | Select-Object -Last 1)
if ($LASTEXITCODE -or !$line -or $line -notmatch '^([0-9a-f]{64})  backups/(g-[0-9]{8}T[0-9]{6}Z[.]tar[.]gz)$') {throw 'Check backup log'}
$hash=$Matches[1]
$name=$Matches[2]
$local=Join-Path $env:TEMP $name
if (Test-Path $local) {throw 'Local file already exists'}
& scp.exe @opts "${Primary}:homelab-adventures-g/backups/$name" $local
if ($LASTEXITCODE -or (Get-FileHash $local).Hash -ne $hash) {throw 'Local verification failed'}
& ssh.exe @opts $Nexus "umask 077 && mkdir -p adventures-backups && test ! -e adventures-backups/$name"
if ($LASTEXITCODE) {throw 'Destination unavailable'}
& scp.exe @opts $local "${Nexus}:adventures-backups/$name"
if ($LASTEXITCODE) {throw 'Copy failed'}
& ssh.exe @opts $Nexus "cd adventures-backups && chmod 600 $name && sha256sum $name | grep ^$hash"
if ($LASTEXITCODE) {throw 'Remote verification failed'}
Remove-Item -LiteralPath $local
Write-Host "Backup verified: $name"
