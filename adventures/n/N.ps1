[CmdletBinding()]
param([Parameter(Mandatory)][string]$Primary,[ValidateSet('Install','Status','Sample','Undo','Client')][string]$Action='Install',[string]$Instance,[ValidateSet(128,256)][int]$Radius=256,[switch]$Measure)
$ErrorActionPreference='Stop'
if($Primary -cnotmatch '^[a-z_][a-z0-9_-]*@192[.]168[.]\d{1,3}[.]\d{1,3}\z'){throw 'Invalid primary'}
function Resolve-GameProfile {
 if($Instance){return (Resolve-Path -LiteralPath $Instance).Path}
 $roots=@("$env:APPDATA/ModrinthApp/profiles","$env:APPDATA/com.modrinth.theseus/profiles","$env:APPDATA/PrismLauncher/instances","$HOME/curseforge/minecraft/Instances","$env:APPDATA/.minecraft")
 $found=@(foreach($root in $roots){
   if(Test-Path -LiteralPath $root){
     $candidates=@($root)
     if($root -notlike '*/.minecraft'){
       foreach($dir in Get-ChildItem -LiteralPath $root -Directory){
         $candidates+=$dir.FullName
         $candidates+=Join-Path $dir.FullName '.minecraft'
         $candidates+=Join-Path $dir.FullName 'minecraft'
       }
     }
     foreach($dir in $candidates){
       if((Test-Path -LiteralPath "$dir/config/DistantHorizons.toml") -and ($dir -match '(?i)homelab|adventures')){$dir}
     }
   }
 })
 if($found.Count -eq 1){return $found[0]}
 Add-Type -AssemblyName System.Windows.Forms
 $dialog=New-Object System.Windows.Forms.FolderBrowserDialog
 $dialog.Description='Elegir la carpeta de juego de Homelab Adventures que contiene mods y config'
 if($dialog.ShowDialog() -ne 'OK'){throw 'Select the game directory with -Instance'}
 return $dialog.SelectedPath
}
if($Action -in @('Install','Client')){
 $dir=Resolve-GameProfile
 $p=Join-Path $dir 'config/DistantHorizons.toml'
 $mods=@(Get-ChildItem -LiteralPath "$dir/mods" -File -Filter '*.jar'|Where-Object Name -match 'distant.*horizon')
 if($mods.Count -ne 1 -or (Get-FileHash -LiteralPath $mods[0].FullName).Hash -ne '8aa2776478dbd6b1a7c549efb09f2ced757dc22acdbc11a3893e7a402b2860d3'){throw 'Expected G1 Distant Horizons 3.4.1 for 1.21.1'}
 $s=[IO.File]::ReadAllText($p)
 $map=@{numberOfThreads='3';lodChunkRenderDistanceRadius="$Radius";enableVanillaFog='false';enableDhFog='false';rendererMode='"DEFAULT"';enableAutoUpdater='false'}
 foreach($key in $map.Keys){
   $re=[regex]('(?m)^([ \t]*'+$key+'[ \t]*=[ \t]*)[^\r\n]+')
   if($re.Matches($s).Count -ne 1){throw "Unexpected DH configuration at $key"}
   $s=$re.Replace($s,('${1}'+$map[$key]))
 }
 Write-Host "Client profile: $dir"
}
if($Action -ne 'Client'){
 $parts=@('set -eu','umask 077','d=$(mktemp -d "$HOME/.local/share/phase-n.XXXXXXXX")','cd "$d"')
 foreach($file in @('phase.py','server.toml','terrain.py','terrain-jm.py')){
    $path=Join-Path $PSScriptRoot $file
    $raw=[Convert]::ToBase64String([IO.File]::ReadAllBytes($path))
    $hash=(Get-FileHash -LiteralPath $path).Hash.ToLower()
    $parts+="echo $raw | base64 -d > $file"
    $parts+="sha256sum $file | grep -q ^$hash"
 }
 $cmd='/usr/bin/python3 -I -u "$d/phase.py" '+$Action
 if($Action -in @('Install','Undo')){$cmd='systemd-run --user --wait --pipe --collect '+$cmd}
 $parts+=$cmd
 [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($parts -join "`n"))) | & ssh.exe -T -o StrictHostKeyChecking=yes -o ServerAliveInterval=15 $Primary 'base64 -di | bash -se'
 if($LASTEXITCODE){throw 'Check G1 output. Client unchanged.'}
}
if($Action -in @('Install','Client')){
 $tmp="$p.$([Guid]::NewGuid().ToString('N'))"
 [IO.File]::WriteAllText($tmp,$s,(New-Object Text.UTF8Encoding($false)))
 [IO.File]::Replace($tmp,$p,"$tmp.bak")
 Write-Host "DH $Radius. Client backup: $tmp.bak"
}

if($Action -eq 'Install' -and $Measure){
 Write-Host 'Listo para entrar. Inicia el juego y recorre el mundo. La prueba espera hasta 10 min.'
 & $PSCommandPath -Primary $Primary -Action Sample
 $log=Join-Path $dir 'logs/latest.log'
 if(Test-Path -LiteralPath $log){
  $hits=Select-String -LiteralPath $log -SimpleMatch 'Level init received for [minecraft:overworld]'
  if($hits){Write-Host 'DH Overworld handshake OK'}else{Write-Warning 'DH handshake not seen in client log'}
 }
}
