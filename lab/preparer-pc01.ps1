<#
preparer-pc01.ps1 - prépare PC01 (Windows 11 Pro) : DNS vers DC01, jonction au domaine dans OU=Rennes,OU=Postes.
À lancer en administrateur sur PC01, dans Windows PowerShell 5.1. Relançable sans risque.

  Set-ExecutionPolicy -Scope Process Bypass -Force
  .\preparer-pc01.ps1
#>
param(
    [string] $IpDc = "10.10.0.10",
    [string] $MotDePasse = "Brumea-Lab-2026!"
)
$ErrorActionPreference = "Stop"

$carte = Get-NetAdapter | Where-Object Status -eq "Up" | Select-Object -First 1
Set-DnsClientServerAddress -InterfaceIndex $carte.ifIndex -ServerAddresses $IpDc
Write-Host "DNS : $IpDc" -ForegroundColor Green

if ((Get-CimInstance Win32_OperatingSystem).Caption -notmatch "Pro|Enterprise|Entreprise|Éducation|Education") {
    Write-Host "ÉCHEC : Windows 11 Famille ne peut pas rejoindre un domaine. Demandez une édition Pro." -ForegroundColor Red
    return
}
if ((Get-CimInstance Win32_ComputerSystem).Domain -eq "brumea.local") {
    Write-Host "OK : PC01 est déjà membre de brumea.local." -ForegroundColor Green
    dsregcmd /status | Select-String "AzureAdJoined|DomainJoined|DomainName"
    return
}
$cred = New-Object PSCredential("BRUMEA\Administrateur", (ConvertTo-SecureString $MotDePasse -AsPlainText -Force))
Write-Host "Jonction au domaine dans OU=Rennes,OU=Postes : la machine va redémarrer."
Add-Computer -DomainName "brumea.local" -NewName "PC01" -OUPath "OU=Rennes,OU=Postes,OU=Brumea,DC=brumea,DC=local" `
    -Credential $cred -Restart -Force
