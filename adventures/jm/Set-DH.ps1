param([Parameter(Mandatory)][string]$Instance,[ValidateSet(128,256)][int]$Radius=128)
$ErrorActionPreference='Stop'
$p=Join-Path $Instance 'config/DistantHorizons.toml'
if(!(Test-Path $p -PathType Leaf)){throw 'Select the instance game folder after running and closing the game once.'}
$p=(Resolve-Path -LiteralPath $p).Path
$s=[IO.File]::ReadAllText($p)
$regex=[regex]'(?m)^(\s*lodChunkRenderDistanceRadius\s*=\s*)[0-9]+'
if($regex.Matches($s).Count -ne 1){throw 'Unknown DH configuration'}
$copy="$p.$([Guid]::NewGuid().ToString('N')).bak"
[IO.File]::Copy($p,$copy)
[IO.File]::WriteAllText($p,$regex.Replace($s,('${1}'+$Radius)),(New-Object Text.UTF8Encoding($false)))
Write-Host "DH $Radius. Backup: $copy"
