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
$bytes = New-Object byte[] 32
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
$rng.GetBytes($bytes)
$rng.Dispose()
$run = [guid]::NewGuid().ToString('N').Substring(0,16)
$env:HOMELABMESH_SESSION = (@{
    targets=$targets; player=$Player; uuid=""; run=$run
    token=([BitConverter]::ToString($bytes).Replace('-','').ToLowerInvariant())
    eula=$true; import=$false; compare=$true; solo=$false; boost95=$false
} | ConvertTo-Json -Compress)
try {
    foreach ($name in @('phytri','atlas','nexus')) {
        Start-Process -FilePath 'powershell.exe' -ArgumentList ('-NoProfile -NoExit -File "'+$PSCommandPath+'" -Node '+$name)
        Start-Sleep -Seconds 1
    }
} finally { Remove-Item Env:HOMELABMESH_SESSION }
Write-Host "K: keep all three SSH windows open. Check result and counts on PHYTRI. No public port."
foreach ($target in $targets.Values) { Write-Host "Stop early: ssh $target 'touch ~/.homelabmesh-f8/$run/STOP'" }
