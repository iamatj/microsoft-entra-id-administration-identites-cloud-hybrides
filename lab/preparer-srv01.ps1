<#
preparer-srv01.ps1 - prépare SRV01 : jonction au domaine, outils (PowerShell 7, Git, Azure CLI, Python,
modules Microsoft.Graph), dépôt de la formation dans C:\formation, application Brumea Dossiers sur le port 8080.
À lancer en administrateur sur SRV01 (Windows Server 2022), dans Windows PowerShell 5.1.
Relançable sans risque. Si la machine rejoint le domaine, elle redémarre : relancez le script
ensuite en BRUMEA\Administrateur.

  Set-ExecutionPolicy -Scope Process Bypass -Force
  .\preparer-srv01.ps1 -Depot https://github.com/iamatj/microsoft-entra-id-administration-identites-cloud-hybrides.git
#>
param(
    [string] $Depot = "https://github.com/iamatj/microsoft-entra-id-administration-identites-cloud-hybrides.git",
    [string] $IpDc = "10.10.0.10",
    [string] $MotDePasse = "Brumea-Lab-2026!"
)
$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$bilan = [ordered]@{}
function Etape($nom) { Write-Host "`n=== $nom ===" -ForegroundColor Cyan }
function Telecharger($url, $fichier) {
    if (-not (Test-Path $fichier)) { Invoke-WebRequest -UseBasicParsing -TimeoutSec 600 -Uri $url -OutFile $fichier }
}
New-Item -ItemType Directory -Force C:\lab\installeurs | Out-Null

# --- 1. DNS et domaine ---------------------------------------------------------------
Etape "1. Jonction au domaine brumea.local"
$carte = Get-NetAdapter | Where-Object Status -eq "Up" | Select-Object -First 1
Set-DnsClientServerAddress -InterfaceIndex $carte.ifIndex -ServerAddresses $IpDc
if ((Get-CimInstance Win32_ComputerSystem).Domain -ne "brumea.local") {
    $cred = New-Object PSCredential("BRUMEA\Administrateur", (ConvertTo-SecureString $MotDePasse -AsPlainText -Force))
    Write-Host "Jonction au domaine : la machine va redémarrer. Relancez ensuite le script en BRUMEA\Administrateur."
    Add-Computer -DomainName "brumea.local" -NewName "SRV01" -Credential $cred -Restart -Force
    return
}
$bilan["Domaine"] = "OK (brumea.local)"

# --- 2. Outils -----------------------------------------------------------------------------
Etape "2. PowerShell 7, Git, Azure CLI, Python"
$outils = @(
    @{ Nom = "PowerShell 7"; Test = "C:\Program Files\PowerShell\7\pwsh.exe"; Url = "https://github.com/PowerShell/PowerShell/releases/download/v7.4.6/PowerShell-7.4.6-win-x64.msi"; Fichier = "pwsh.msi"; Args = "/qn ADD_PATH=1" },
    @{ Nom = "Git"; Test = "C:\Program Files\Git\cmd\git.exe"; Url = "https://github.com/git-for-windows/git/releases/download/v2.47.1.windows.1/Git-2.47.1-64-bit.exe"; Fichier = "git.exe"; Args = "/VERYSILENT /NORESTART" },
    @{ Nom = "Azure CLI"; Test = "C:\Program Files\Microsoft SDKs\Azure\CLI2\wbin\az.cmd"; Url = "https://aka.ms/installazurecliwindowsx64"; Fichier = "azcli.msi"; Args = "/qn" },
    @{ Nom = "Python"; Test = "C:\Brumea\python\python.exe"; Url = "https://www.python.org/ftp/python/3.12.8/python-3.12.8-amd64.exe"; Fichier = "python.exe"; Args = "/quiet InstallAllUsers=1 TargetDir=C:\Brumea\python PrependPath=0 Include_test=0" }
)
foreach ($o in $outils) {
    if (Test-Path $o.Test) { $bilan[$o.Nom] = "OK (déjà installé)"; continue }
    try {
        $f = "C:\lab\installeurs\$($o.Fichier)"
        Telecharger $o.Url $f
        if ($f -like "*.msi") { Start-Process msiexec.exe -ArgumentList "/i `"$f`" $($o.Args)" -Wait }
        else { Start-Process $f -ArgumentList $o.Args -Wait }
        $bilan[$o.Nom] = if (Test-Path $o.Test) { "OK" } else { "ÉCHEC : installeur lancé, $($o.Test) absent" }
    } catch { $bilan[$o.Nom] = "ÉCHEC : $($_.Exception.Message)" }
}
$env:Path = [Environment]::GetEnvironmentVariable("Path", "Machine")

# --- 3. Modules PowerShell -----------------------------------------------------------------
Etape "3. Modules Microsoft.Graph (dans PowerShell 7, quelques minutes)"
$pwsh = "C:\Program Files\PowerShell\7\pwsh.exe"
if (Test-Path $pwsh) {
    & $pwsh -NoProfile -Command @'
Set-PSRepository PSGallery -InstallationPolicy Trusted
foreach ($m in "Microsoft.Graph", "Microsoft.Graph.Beta") {
    if (-not (Get-Module -ListAvailable $m)) { Install-Module $m -Scope AllUsers -Force -AllowClobber }
}
'@
    $bilan["Microsoft.Graph"] = if (& $pwsh -NoProfile -Command "[bool](Get-Module -ListAvailable Microsoft.Graph.Authentication)") { "OK" } else { "ÉCHEC : Install-Module Microsoft.Graph dans pwsh" }
}
Install-WindowsFeature RSAT-AD-PowerShell, GPMC | Out-Null
$bilan["RSAT AD et GPMC"] = "OK"

# --- 4. Dépôt de la formation ---------------------------------------------------------------
Etape "4. Dépôt dans C:\formation"
$git = "C:\Program Files\Git\cmd\git.exe"
if (-not (Test-Path C:\formation\.git)) { & $git clone $Depot C:\formation }
else { & $git -C C:\formation fetch --all }
$bilan["Dépôt"] = if (Test-Path C:\formation\.git) { "OK (C:\formation)" } else { "ÉCHEC : git clone $Depot C:\formation" }

# --- 5. Brumea Dossiers --------------------------------------------------------------------
Etape "5. Brumea Dossiers (port 8080)"
$py = "C:\Brumea\python\python.exe"
New-Item -ItemType Directory -Force C:\Brumea\dossiers | Out-Null
if (-not (Test-Path C:\Brumea\dossiers\config.env)) {
    Copy-Item C:\formation\app\config.env.exemple C:\Brumea\dossiers\config.env
}
& $py -m pip install --quiet --disable-pip-version-check -r C:\formation\app\requirements.txt
if (-not (Get-ScheduledTask -TaskName BrumeaDossiers -ErrorAction SilentlyContinue)) {
    $action = New-ScheduledTaskAction -Execute $py -Argument "C:\formation\app\app.py" -WorkingDirectory "C:\formation\app"
    $declencheur = New-ScheduledTaskTrigger -AtStartup
    $reglages = New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1)
    Register-ScheduledTask -TaskName BrumeaDossiers -Action $action -Trigger $declencheur -Settings $reglages -User "SYSTEM" -RunLevel Highest | Out-Null
}
if (-not (Get-NetFirewallRule -DisplayName "Brumea Dossiers 8080" -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -DisplayName "Brumea Dossiers 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow | Out-Null
}
Stop-ScheduledTask BrumeaDossiers -ErrorAction SilentlyContinue
Start-ScheduledTask BrumeaDossiers
Start-Sleep -Seconds 8
try {
    $etat = Invoke-RestMethod -TimeoutSec 10 http://localhost:8080/healthz
    $bilan["Brumea Dossiers"] = "OK (version $($etat.version), mode $($etat.mode))"
} catch { $bilan["Brumea Dossiers"] = "ÉCHEC : lancer à la main C:\Brumea\python\python.exe C:\formation\app\app.py pour voir l'erreur" }

# --- 6. TLS 1.2 pour .NET (prérequis d'Entra Connect) --------------------------------------
Etape "6. TLS 1.2 pour .NET Framework"
foreach ($cle in "HKLM:\SOFTWARE\Microsoft\.NETFramework\v4.0.30319", "HKLM:\SOFTWARE\WOW6432Node\Microsoft\.NETFramework\v4.0.30319") {
    New-Item $cle -Force | Out-Null
    New-ItemProperty $cle -Name SchUseStrongCrypto -Value 1 -PropertyType DWord -Force | Out-Null
    New-ItemProperty $cle -Name SystemDefaultTlsVersions -Value 1 -PropertyType DWord -Force | Out-Null
}
$bilan["TLS 1.2"] = "OK"

# --- Bilan ----------------------------------------------------------------------------------
Write-Host "`n=== Bilan SRV01 ===" -ForegroundColor Cyan
foreach ($e in $bilan.GetEnumerator()) {
    $couleur = if ($e.Value -like "ÉCHEC*") { "Red" } else { "Green" }
    Write-Host ("{0,-18} {1}" -f $e.Key, $e.Value) -ForegroundColor $couleur
}
