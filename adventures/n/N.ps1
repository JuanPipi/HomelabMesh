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
 if((Split-Path -Leaf $dir) -eq 'mods'){$dir=Split-Path -Parent $dir}
 $modsDir=Join-Path $dir 'mods'
 if(!(Test-Path -LiteralPath $modsDir -PathType Container)){throw "Missing mods folder in $dir"}
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $expected='8aa2776478dbd6b1a7c549efb09f2ced757dc22acdbc11a3893e7a402b2860d3'
 $fileName='DistantHorizons-3.4.1-1.21.1-fabric-neoforge.jar'
 $target=Join-Path $modsDir $fileName
 $keep=$null
 $old=@()
 foreach($jar in Get-ChildItem -LiteralPath $modsDir -Filter '*.jar' -File -Force){
   $isDH=$false
   $zip=[IO.Compression.ZipFile]::OpenRead($jar.FullName)
   try{
     $entry=$zip.GetEntry('fabric.mod.json')
     if($null -ne $entry -and $entry.Length -le 2097152){
       $reader=New-Object IO.StreamReader($entry.Open())
       try{$metadata=$reader.ReadToEnd()}finally{$reader.Dispose()}
       if($metadata -match '"id"\s*:\s*"distanthorizons"'){
         $isDH=($metadata | ConvertFrom-Json).id -eq 'distanthorizons'
       }
     }
   }finally{$zip.Dispose()}
   if(!$isDH){continue}
   $digest=(Get-FileHash -LiteralPath $jar.FullName -Algorithm SHA256).Hash
   Write-Host "DH: $($jar.Name) SHA256 $digest"
   if(!$keep -and $digest -eq $expected){$keep=$jar.FullName}else{$old+=$jar.FullName}
 }
 if(!$keep -and (Test-Path -LiteralPath $target) -and $old -notcontains $target){throw "Unrecognized file preserved: $target"}
 $backup=Join-Path $dir ('Homelab-N-backups/'+[Guid]::NewGuid().ToString('N'))
 [void][IO.Directory]::CreateDirectory($backup)
 $stage=Join-Path $backup 'download.partial'
 if(!$keep){
   Write-Host 'Downloading Distant Horizons 3.4.1 from Modrinth...'
   [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
   Invoke-WebRequest -UseBasicParsing -Uri "https://cdn.modrinth.com/data/uCdwusMi/versions/BoqqUsRP/$fileName" -OutFile $stage -TimeoutSec 180
   if((Get-FileHash -LiteralPath $stage -Algorithm SHA256).Hash -ne $expected){throw 'DH download integrity error'}
 }
 $p=Join-Path $dir 'config/DistantHorizons.toml'
 $s=''
 if([IO.File]::Exists($p)){$s=[IO.File]::ReadAllText($p)}
 $map=@{numberOfThreads='3';lodChunkRenderDistanceRadius="$Radius";enableVanillaFog='false';enableDhFog='false';rendererMode='"DEFAULT"';enableAutoUpdater='false'}
 foreach($key in $map.Keys){
   $re=[regex]('(?m)^([ \t]*'+$key+'[ \t]*=[ \t]*)[^\r\n]+')
 if($re.Matches($s).Count -ne 1 -or $s -notmatch '(?m)^_version\s*=\s*6\s*$'){
   Write-Host 'Using fresh DH v6 configuration. Previous settings will be backed up.'
   $s=@"
_version = 6
[common.multiThreading]
numberOfThreads = 3
[client.advanced.autoUpdater]
enableAutoUpdater = false
[client.advanced.debugging]
rendererMode = "DEFAULT"
[client.advanced.graphics.quality]
lodChunkRenderDistanceRadius = $Radius
[client.advanced.graphics.fog]
enableVanillaFog = false
enableDhFog = false
"@
   break
 }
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
 [void][IO.Directory]::CreateDirectory((Split-Path -Parent $p))
 $tmp=Join-Path $backup 'prepared.toml'
 [IO.File]::WriteAllText($tmp,$s,(New-Object Text.UTF8Encoding($false)))
 $moved=@()
 $added=$false
 try{
   foreach($src in $old){
     $dest=Join-Path $backup ([IO.Path]::GetFileName($src))
     [IO.File]::Move($src,$dest)
     $moved+=$src
   }
   if(!$keep){
     [IO.File]::Move($stage,$target)
     $added=$true
     $keep=$target
   }
   if((Get-FileHash -LiteralPath $keep -Algorithm SHA256).Hash -ne $expected){throw 'Client JAR verification failed'}
   if([IO.File]::Exists($p)){[IO.File]::Replace($tmp,$p,(Join-Path $backup 'DistantHorizons.toml'))}
   else{[IO.File]::Move($tmp,$p)}
 }catch{
   if($added){[IO.File]::Move($target,$stage)}
   foreach($src in $moved){[IO.File]::Move((Join-Path $backup ([IO.Path]::GetFileName($src))),$src)}
   throw
 }
 Write-Host "DH 3.4.1 OK. Radius $Radius. Backup: $backup"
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
