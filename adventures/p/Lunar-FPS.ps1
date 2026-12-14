param([switch]$Restore,[string]$Instance=(Join-Path $HOME '.lunarclient/profiles/homelab-adventures'))
$ErrorActionPreference='Stop'
if(Get-Process -Name javaw,java -ErrorAction SilentlyContinue){throw 'Cerra Minecraft y los procesos de Java primero.'}
$root=(Resolve-Path -LiteralPath $Instance).Path
$paths=@((Join-Path $root 'options.txt'),(Join-Path $root 'config/DistantHorizons.toml'))
$backup=Join-Path $root 'Homelab-FPS-backups'
$utf=[Text.UTF8Encoding]::new($false)
function Set-NumericSetting([string]$content,[string]$key,[int]$value) {
 $rx=[regex]('(?m)^([ \t]*'+$key+'[ \t]*[:=][ \t]*)[0-9]+(?=[ \t]*\r?$)')
 if($rx.Matches($content).Count -ne 1){throw "No pude identificar $key. Sin cambios."}
 return $rx.Replace($content,('${1}'+$value))
}
$before=@([IO.File]::ReadAllText($paths[0]),[IO.File]::ReadAllText($paths[1]))
if($Restore){
 $src=[IO.File]::ReadAllText((Join-Path $backup 'last.txt')).Trim()
 if($src -notmatch '^[a-f0-9]{32}$'){throw 'Backup invalido'}
 $src=Join-Path $backup $src
 $after=@([IO.File]::ReadAllText((Join-Path $src 'options.txt')),[IO.File]::ReadAllText((Join-Path $src 'DistantHorizons.toml')))
}else{
 $normal=Set-NumericSetting $before[0] renderDistance 10
 $dh=Set-NumericSetting $before[1] lodChunkRenderDistanceRadius 128
 $dh=Set-NumericSetting $dh numberOfThreads 2
 $after=@($normal,$dh)
}
if($after[0] -ceq $before[0] -and $after[1] -ceq $before[1]){Write-Host 'Ya configurado';return}
$id=[guid]::NewGuid().ToString('N')
$dest=Join-Path $backup $id
[void][IO.Directory]::CreateDirectory($dest)
foreach($p in $paths){[IO.File]::Copy($p,(Join-Path $dest ([IO.Path]::GetFileName($p))))}
try{
 for($i=0;$i -lt 2;$i++){
  [IO.File]::WriteAllText($paths[$i],$after[$i],$utf)
  if([IO.File]::ReadAllText($paths[$i]) -cne $after[$i]){throw 'Fallo de escritura'}
 }
 if(!$Restore){[IO.File]::WriteAllText((Join-Path $backup 'last.txt'),$id,$utf)}
}catch{
 foreach($p in $paths){[IO.File]::Copy((Join-Path $dest ([IO.Path]::GetFileName($p))),$p,$true)}
 throw
}
if($Restore){Write-Host 'Perfil restaurado'}else{Write-Host 'Lunar OK: 10 chunks, DH 128, DH 2 hilos'}
Write-Host "Respaldo: $dest"
