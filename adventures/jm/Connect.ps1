param([Parameter(Mandatory)][string]$Server,[int]$Port=0)
$ErrorActionPreference='Stop'
function Read-MeshInt($Stream) {
    $value=0
    for($shift=0;$shift -le 28;$shift+=7) {
        $part=$Stream.ReadByte()
        if($part -lt 0){throw 'Unexpected EOF'}
        $value=$value -bor (($part -band 127) -shl $shift)
        if($part -lt 128){return $value}
    }
    throw 'Invalid VarInt'
}
$target=$Server
if(!$Port){
 $srv=Resolve-DnsName -Name "_minecraft._tcp.$Server" -Type SRV | Where-Object {$_.Type -eq 'SRV'} | Sort-Object Priority | Select-Object -First 1
 if(!$srv){throw 'No SRV record. Supply -Port explicitly.'}
 $Port=[int]$srv.Port
 $target=$srv.NameTarget.TrimEnd('.')
}
if($Port -lt 1 -or $Port -gt 65535 -or $Server.Length -gt 119){throw 'Invalid host or port'}
Write-Host "Testing ${target}:$Port"
$c=New-Object Net.Sockets.TcpClient
try{
 $watch=[Diagnostics.Stopwatch]::StartNew()
 if(!$c.ConnectAsync($target,$Port).Wait(7000)){throw 'Connect timeout'}
 $s=$c.GetStream()
 $s.ReadTimeout=6000
 $domain=[Text.Encoding]::ASCII.GetBytes($Server)
 [byte[]]$msg=@((7+$domain.Length),0,255,5,$domain.Length)+$domain+@(($Port -shr 8),($Port -band 255),1,1,0)
 $s.Write($msg,0,$msg.Length)
 $len=Read-MeshInt $s
 if($len -lt 1 -or $len -gt 1048576 -or (Read-MeshInt $s) -ne 0){throw 'Invalid response'}
 $size=Read-MeshInt $s
 if($size -lt 1 -or $size -gt $len){throw 'Invalid length'}
 $data=New-Object byte[] $size
 $pos=0
 while($pos -lt $size){
  $n=$s.Read($data,$pos,$size-$pos)
  if($n -le 0){throw 'EOF'}
  $pos+=$n
 }
 $watch.Stop()
 $r=[Text.Encoding]::UTF8.GetString($data)|ConvertFrom-Json
 if($r.version.protocol -ne 767 -or ($r.description|ConvertTo-Json -Depth 8) -notmatch 'Homelab Adventures'){throw 'Different server or version'}
 Write-Host "G1 OK $($r.version.name) online=$($r.players.online) max=$($r.players.max) status_ms=$($watch.ElapsedMilliseconds)"
}finally{$c.Dispose()}
