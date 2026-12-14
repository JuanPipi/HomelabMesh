param([Parameter(Mandatory)][string]$Primary,[Parameter(Mandatory)][string]$Atlas,[Parameter(Mandatory)][string]$Nexus,[string]$Tunnel,[switch]$AcceptEula)
$ErrorActionPreference='Stop'
if(!$AcceptEula){throw 'Review https://aka.ms/MinecraftEULA before enabling the three test instances.'}
& "$PSScriptRoot/Install.ps1" -Primary $Primary -Tunnel $Tunnel
& "$PSScriptRoot/lan/pilot.ps1" -Primary $Primary -Atlas $Atlas -Nexus $Nexus -Player Lab -Compare -AcceptEula
