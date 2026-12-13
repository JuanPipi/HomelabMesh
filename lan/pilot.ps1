[CmdletBinding()]
param(
    [string]$Primary,
    [string]$Atlas,
    [string]$Nexus,
    [string]$Player,
    [switch]$AcceptEula,
    [switch]$ImportCache,
    [switch]$Compare,
    [switch]$Solo,
    [switch]$Boost95,
    [string[]]$StopRuns,
    [ValidateSet('phytri','atlas','nexus')][string]$Node,
    [switch]$CheckOnly
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
function Read-MeshSource([string]$RelativePath) {
    [IO.File]::ReadAllText((Join-Path $root $RelativePath),[Text.Encoding]::UTF8)
}
function Encode-MeshText([string]$Text) {
    [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text))
}
function New-MeshPayload($Config) {
    $packet = @{
        config=$Config
        pins=((Read-MeshSource 'lan/assets.json') | ConvertFrom-Json)
        sources=@{'hub.py'=(Read-MeshSource 'live/hub.py'); 'publish.py'=(Read-MeshSource 'live/publish.py')}
    }
    $data = Encode-MeshText ($packet | ConvertTo-Json -Depth 10 -Compress)
    $code = Encode-MeshText (Read-MeshSource 'lan/pilot.py')
    return "import base64,json; exec(base64.b64decode('$code')); p=json.loads(base64.b64decode('$data')); run(p['config'],p['pins'],p['sources'])"
}
function Read-MeshInt($Stream) {
    $value = 0
    for ($shift=0; $shift -le 28; $shift+=7) {
        $part = $Stream.ReadByte()
        if ($part -lt 0) {throw 'EOF'}
        $value = $value -bor (($part -band 127) -shl $shift)
        if ($part -lt 128) {return $value}
    }
    throw 'Invalid status packet'
}
function Test-MeshServer([string]$Address,[string]$Marker) {
    $socket = New-Object System.Net.Sockets.TcpClient
    try {
        if (-not $socket.ConnectAsync($Address,25665).Wait(1500)) {return $false}
        $stream = $socket.GetStream()
        $stream.ReadTimeout = 3000
        $domain = [Text.Encoding]::ASCII.GetBytes($Address)
        # Status handshake, protocol 767, port 25665.
        [byte[]]$data = @((7+$domain.Length),0,255,5,$domain.Length) + $domain + @(100,65,1,1,0)
        $stream.Write($data,0,$data.Length)
        $length = Read-MeshInt $stream
        if ($length -gt 1048576 -or (Read-MeshInt $stream) -ne 0) {return $false}
        $size = Read-MeshInt $stream
        if ($size -gt $length -or $size -lt 1) {return $false}
        $bytes = New-Object byte[] $size
        $pos = 0
        while ($pos -lt $size) {
            $n = $stream.Read($bytes,$pos,$size-$pos)
            if ($n -eq 0) {return $false}
            $pos += $n
        }
        $status = [Text.Encoding]::UTF8.GetString($bytes) | ConvertFrom-Json
        return ($status.version.protocol -eq 767 -and ($status.description | ConvertTo-Json -Depth 6).Contains($Marker))
    } catch {return $false} finally {$socket.Dispose()}
}
if ($CheckOnly) {
    $sample = New-MeshPayload @{node='test'}
    Write-Output $sample
    return
}
if ($Node) {
    if (-not $env:HOMELABMESH_SESSION) {throw 'Use the main launcher.'}
    $session = $env:HOMELABMESH_SESSION | ConvertFrom-Json
    Remove-Item Env:HOMELABMESH_SESSION
    $target = $session.targets.$Node
    $cfg = @{
        player=$session.player; uuid=$session.uuid; token=$session.token; node=$Node
        ip=$target.Split('@')[1]; run=$session.run; eula=$session.eula; import=$session.import; compare=$session.compare; solo=$session.solo; boost95=$session.boost95
    }
    $Host.UI.RawUI.WindowTitle = "HomelabMesh $Node"
    Write-Host "HomelabMesh $Node | $target | $($session.run)"
    $forward = if ($Node -eq 'phytri') {'-L'} else {'-R'}
    $paramsSSH = @('-T','-o','StrictHostKeyChecking=yes','-o','ExitOnForwardFailure=yes',
        '-o','ServerAliveInterval=10','-o','ServerAliveCountMax=3','-o','ConnectTimeout=10',
        $forward,'127.0.0.1:29555:127.0.0.1:29555',$target,'python3 -u -')
    New-MeshPayload $cfg | & ssh.exe @paramsSSH
    if ($LASTEXITCODE -ne 0) {throw "SSH or pilot failed on $Node ($LASTEXITCODE)"}
    return
}
if ($Solo -and !$Compare) {throw 'Use -Solo with -Compare'}
if (-not $AcceptEula) {throw 'Review https://aka.ms/MinecraftEULA and specify -AcceptEula only if you accept.'}
if ($Player -notmatch '^[a-zA-Z0-9_]{1,16}$') {throw 'Provide the Java edition user name.'}
$targets = @{phytri=$Primary;atlas=$Atlas;nexus=$Nexus}
foreach ($target in $targets.Values) {
    if ($target -notmatch '^[a-zA-Z_][a-zA-Z0-9_-]*@(?:192\.168|10\.\d{1,3}|172\.(?:1[6-9]|2[0-9]|3[01]))\.\d{1,3}\.\d{1,3}$') {
        throw 'Use user@private-IPv4 for each node.'
    }
    $ip = $target.Split('@')[1]
    if (([ipaddress]$ip).ToString() -ne $ip) {throw 'Invalid address'}
    & ssh-keygen.exe -F $ip | Out-Null
    if ($LASTEXITCODE -ne 0) {throw "Verify SSH host identity first: $target"}
}
if (@($targets.Values | ForEach-Object { $_.Split('@')[1] } | Sort-Object -Unique).Count -ne 3) {
    throw 'Three separate IP addresses required.'
}
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try { $profileMC = Invoke-RestMethod -Uri "https://api.minecraftservices.com/minecraft/profile/lookup/name/$Player" }
catch { $profileMC = Invoke-RestMethod -Uri "https://api.mojang.com/users/profiles/minecraft/$Player" }
if ($profileMC.name -ne $Player -or $profileMC.id -notmatch '^[a-f0-9]{32}$') {throw 'Unable to verify Minecraft profile.'}
if ($StopRuns) {
    foreach ($id in $StopRuns) {
        if ($id -cnotmatch '^[0-9a-f]{16}\z') {throw 'Invalid previous run ID'}
    }
    $src = Encode-MeshText (Read-MeshSource 'lan/pilot.py')
    $ids = $StopRuns -join ','
    $stopCode = "import base64; exec(base64.b64decode('$src')); stop_runs('$ids'.split(','))"
    foreach ($target in @($Atlas,$Nexus,$Primary)) {
        Write-Host "Waiting for previous sessions on $target"
        $stopCode | & ssh.exe -T -o StrictHostKeyChecking=yes -o ConnectTimeout=10 $target 'python3 -u -'
        if ($LASTEXITCODE -ne 0) {throw "Unable to verify shutdown on $target. Launch canceled."}
    }
    Start-Sleep -Seconds 3
    if ([Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq 29555 }) {
        throw 'Local port 29555 still in use. Check previous SSH windows before retrying.'
    }
}
$bytes = New-Object byte[] 32
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
$rng.GetBytes($bytes)
$rng.Dispose()
$run = [guid]::NewGuid().ToString('N').Substring(0,16)
$env:HOMELABMESH_SESSION = (@{
    targets=$targets; player=$profileMC.name; uuid=$profileMC.id; run=$run
    token=([BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant())
    eula=$true; import=[bool]$ImportCache; compare=[bool]$Compare; solo=[bool]$Solo; boost95=[bool]$Boost95
} | ConvertTo-Json -Compress)
try {
    foreach ($name in @('phytri','atlas','nexus')) {
        Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -NoExit -File "'+$PSCommandPath+'" -Node '+$name)
        Start-Sleep -Seconds 1
    }
} finally { Remove-Item Env:HOMELABMESH_SESSION }
Write-Host "Keep all three SSH windows open. Wait for READY phytri and metrics from all three nodes."
Write-Host "To stop all three from this terminal:"
foreach ($target in $targets.Values) {
    Write-Host "ssh $target 'touch ~/.homelabmesh-f8/$run/STOP'"
}

$address = $Primary.Split('@')[1]
for ($attempt=0; $attempt -lt 180; $attempt++) {
    if (Test-MeshServer $address "HomelabMesh F9 $run") {
        Write-Host "LAN OK: ${address}:25665 (Java 1.21.1)" -ForegroundColor Green
        if ($Compare) {Write-Host 'Wait for play_mode on PHYTRI before joining.'}
        return
    }
    Start-Sleep -Seconds 5
}
throw 'No LAN status response for this run. Check the PHYTRI terminal.'
