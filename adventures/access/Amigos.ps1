param([string]$Destino=(Join-Path $HOME 'Homelab-Amigos'))
$ErrorActionPreference='Stop'
[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.IO.Compression.FileSystem
if(Test-Path -LiteralPath $Destino){throw "La carpeta ya existe. Elegi otra carpeta vacia con -Destino."}
$tmp=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
$stage=Join-Path $tmp 'perfil'
$mods=Join-Path $stage 'mods'
$cfg=Join-Path $stage 'config'
[void][IO.Directory]::CreateDirectory($mods)
[void][IO.Directory]::CreateDirectory($cfg)
$pack=Join-Path $tmp 'pack.zip'
$wc=New-Object Net.WebClient
try {
 $wc.DownloadFile('https://raw.githubusercontent.com/JuanPipi/HomelabMesh/c6746d90ecaec5b3ea1f24398d6f5a4a7c4ae029/adventures/jm/Adventures-DH128.mrpack',$pack)
 if((Get-FileHash -LiteralPath $pack).Hash -ne '598c00b12415c101e4bff3cf17cfdce3ceba49710c8b930de85423f4a5da4d00'){throw 'Error de integridad'}
 $zip=[IO.Compression.ZipFile]::OpenRead($pack)
 try {
  $reader=[IO.StreamReader]::new($zip.GetEntry('modrinth.index.json').Open())
  try {$index=ConvertFrom-Json -InputObject $reader.ReadToEnd()} finally {$reader.Dispose()}
  [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry('overrides/config/DistantHorizons.toml'),(Join-Path $cfg 'DistantHorizons.toml'))
 } finally {$zip.Dispose()}
 $i=0
 foreach($file in $index.files){
  $i++
  $name=Split-Path -Leaf $file.path
  $path=Join-Path $mods $name
  Write-Host "$i/57 $name"
  for($tryNum=1;$tryNum -le 3;$tryNum++){
   try {
    $wc.DownloadFile($file.downloads[0],$path)
    if((Get-FileHash -LiteralPath $path -Algorithm SHA512).Hash -ne $file.hashes.sha512){throw "Error de integridad $name"}
    break
   } catch {if($tryNum -eq 3){throw}; Start-Sleep -Seconds 2}
  }
 }
 if($i -ne 57){throw 'Pack incompleto'}
 [IO.Directory]::Move($stage,$Destino)
 Write-Host "Listo. Usa esta carpeta de juego con Fabric 0.20.1, Minecraft 1.21.1 y Java 21: $Destino"
} finally {$wc.Dispose(); [IO.Directory]::Delete($tmp,$true)}
