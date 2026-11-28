<#
preparer-dc01.ps1 - prépare DC01 : forêt brumea.local, OU, comptes, groupes, GPO de départ, modèles ADMX Edge.
À lancer en administrateur sur DC01 (Windows Server 2022), dans Windows PowerShell 5.1.
Relançable sans risque : chaque étape vérifie ce qui existe déjà.
  1er passage : installe AD DS et crée la forêt, puis la machine redémarre.
  2e passage (après redémarrage, en BRUMEA\Administrateur) : OU, comptes, groupes, GPO, ADMX.

  Set-ExecutionPolicy -Scope Process Bypass -Force
  .\preparer-dc01.ps1 -NN 01 -Domaine brumea01.<domaine-du-lab>
#>
param(
    [string] $NN = "01",
    [string] $Domaine = "",                     # brumeaNN.<domaine-du-lab> ; vide = adresses en onmicrosoft.com
    [string] $MotDePasse = "Brumea-Lab-2026!",
    [string] $Csv = "$PSScriptRoot\..\donnees\annuaire-ad.csv"
)
$ErrorActionPreference = "Stop"
$Tenant = "brumea$NN.onmicrosoft.com"
$bilan = [ordered]@{}
function Etape($nom) { Write-Host "`n=== $nom ===" -ForegroundColor Cyan }

# --- 1. Rôle AD DS et forêt ----------------------------------------------------
Etape "1. AD DS"
if ((Get-CimInstance Win32_ComputerSystem).DomainRole -lt 4) {
    if (-not (Get-WindowsFeature AD-Domain-Services).Installed) {
        Install-WindowsFeature AD-Domain-Services, GPMC, RSAT-AD-PowerShell -IncludeManagementTools | Out-Null
    }
    $mdp = ConvertTo-SecureString $MotDePasse -AsPlainText -Force
    Write-Host "Création de la forêt brumea.local : la machine va redémarrer. Relancez ensuite le script en BRUMEA\Administrateur."
    Install-ADDSForest -DomainName "brumea.local" -DomainNetbiosName "BRUMEA" -SafeModeAdministratorPassword $mdp `
        -InstallDns -Force
    return
}
Import-Module ActiveDirectory, GroupPolicy
$racine = (Get-ADDomain).DistinguishedName   # DC=brumea,DC=local
$bilan["Forêt brumea.local"] = "OK"

# --- 2. OU -------------------------------------------------------------------------
Etape "2. Unités d'organisation"
function Assurer-OU($nom, $parent) {
    if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$nom'" -SearchBase $parent -SearchScope OneLevel -ErrorAction SilentlyContinue)) {
        New-ADOrganizationalUnit -Name $nom -Path $parent -ProtectedFromAccidentalDeletion $true
    }
    "OU=$nom,$parent"
}
$brumea   = Assurer-OU "Brumea" $racine
$null     = Assurer-OU "Siege" $brumea
$cabinets = Assurer-OU "Cabinets" $brumea
foreach ($c in "Rennes", "Lorient", "Vannes") { $null = Assurer-OU $c $cabinets }
$null     = Assurer-OU "Quimper" $brumea
$postes   = Assurer-OU "Postes" $brumea
foreach ($c in "Lorient", "Rennes") { $null = Assurer-OU $c $postes }
$groupes  = Assurer-OU "Groupes" $brumea
$service  = Assurer-OU "Comptes-Service" $brumea
$bilan["OU"] = "OK"

# --- 3. Comptes ----------------------------------------------------------------------
Etape "3. Comptes"
$smtp = if ($Domaine) { $Domaine } else { $Tenant }
$mdp = ConvertTo-SecureString $MotDePasse -AsPlainText -Force
$annuaire = Import-Csv $Csv -Encoding UTF8
foreach ($l in $annuaire) {
    $morceaux = @($l.ou -split "/" | ForEach-Object { "OU=$_" })
    [array]::Reverse($morceaux)
    $ouDn = ($morceaux -join ",") + ",$brumea"
    if (-not (Get-ADUser -Filter "SamAccountName -eq '$($l.sam)'" -ErrorAction SilentlyContinue)) {
        New-ADUser -Name "$($l.prenom) $($l.nom)" -GivenName $l.prenom -Surname $l.nom -SamAccountName $l.sam `
            -UserPrincipalName "$($l.sam)@brumea.local" -DisplayName "$($l.prenom) $($l.nom)" `
            -Department $l.service -Title $l.fonction -Office $l.cabinet -Company "Brumea" `
            -EmailAddress "$($l.sam)@$smtp" -Path $ouDn -AccountPassword $mdp -Enabled $true -PasswordNeverExpires $true
    }
}
if (-not (Get-ADUser -Filter "SamAccountName -eq 'svc-sauvegarde'" -ErrorAction SilentlyContinue)) {
    New-ADUser -Name "svc-sauvegarde" -SamAccountName "svc-sauvegarde" -UserPrincipalName "svc-sauvegarde@brumea.local" `
        -Description "Compte de service du logiciel de sauvegarde (mot de passe connu de 3 personnes)" `
        -Path $service -AccountPassword $mdp -Enabled $true -PasswordNeverExpires $true
}
# Piège du TP 04 : deux comptes avec la même adresse secondaire (AttributeValueMustBeUnique)
Set-ADUser k.lefloch -Replace @{ proxyAddresses = @("SMTP:k.lefloch@$smtp", "smtp:accueil@$smtp") }
Set-ADUser e.cariou  -Replace @{ proxyAddresses = @("SMTP:e.cariou@$smtp", "smtp:accueil@$smtp") }
# j.martin : même adresse que le compte cloud julien.martin créé par le prestataire (correspondance souple)
Set-ADUser j.martin -EmailAddress "julien.martin@$smtp" -Replace @{ proxyAddresses = @("SMTP:julien.martin@$smtp") }
$bilan["Comptes"] = "OK ($(@(Get-ADUser -Filter * -SearchBase $brumea).Count) comptes sous OU=Brumea)"

# --- 4. Groupes ----------------------------------------------------------------------
Etape "4. Groupes"
$membres = @{
    "GG-Comptabilite"   = @($annuaire | Where-Object service -eq "Comptabilite" | ForEach-Object sam)
    "GG-Paie"           = @($annuaire | Where-Object service -eq "Paie" | ForEach-Object sam)
    "GG-Direction"      = @("g.lebihan", "a.guillou")
    "GG-Informatique"   = @("y.morvan", "i.haddad")
    "GG-Postes-Lorient" = @()    # vide : c'est le piège du TP 03
}
foreach ($g in $membres.Keys) {
    if (-not (Get-ADGroup -Filter "Name -eq '$g'" -ErrorAction SilentlyContinue)) {
        New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path $groupes
    }
    if ($membres[$g].Count) { Add-ADGroupMember $g -Members $membres[$g] }
}
$bilan["Groupes"] = "OK"

# --- 5. Postes de Lorient (objets ordinateurs) -------------------------------------
Etape "5. Ordinateurs de Lorient"
foreach ($p in "LOR-PC01", "LOR-PC02", "LOR-PC03") {
    if (-not (Get-ADComputer -Filter "Name -eq '$p'" -ErrorAction SilentlyContinue)) {
        New-ADComputer -Name $p -Path "OU=Lorient,$postes" -Enabled $true
    }
}
$bilan["Postes de Lorient"] = "OK"

# --- 6. GPO de départ -------------------------------------------------------------
Etape "6. GPO-Verrouillage-Ecran (filtrée sur un groupe vide)"
if (-not (Get-GPO -Name "GPO-Verrouillage-Ecran" -ErrorAction SilentlyContinue)) {
    $nom = "GPO-Verrouillage-Ecran"
    $cle = "HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop"
    New-GPO -Name $nom -Comment "Verrouillage après 10 min - exigé par l'assureur" | Out-Null
    Set-GPRegistryValue -Name $nom -Key $cle -ValueName "ScreenSaveActive"    -Type String -Value "1"   | Out-Null
    Set-GPRegistryValue -Name $nom -Key $cle -ValueName "ScreenSaverIsSecure" -Type String -Value "1"   | Out-Null
    Set-GPRegistryValue -Name $nom -Key $cle -ValueName "ScreenSaveTimeOut"   -Type String -Value "600" | Out-Null
    New-GPLink -Name $nom -Target $postes | Out-Null
    # Le piège : « Utilisateurs authentifiés » ne garde que la lecture, et l'application va à un groupe vide
    Set-GPPermission -Name $nom -TargetName "Authenticated Users" -TargetType Group -PermissionLevel GpoRead -Replace | Out-Null
    Set-GPPermission -Name $nom -TargetName "GG-Postes-Lorient" -TargetType Group -PermissionLevel GpoApply | Out-Null
}
$bilan["GPO de départ"] = "OK"

# --- 7. Modèles ADMX Edge -------------------------------------------------------------
Etape "7. Modèles ADMX Microsoft Edge (TP 03)"
New-Item -ItemType Directory -Force C:\lab\admx | Out-Null
$archive = "C:\lab\admx\MicrosoftEdgePolicyTemplates.zip"
if (Test-Path $archive) { $bilan["ADMX Edge"] = "OK (déjà présent)" }
else {
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest -UseBasicParsing -TimeoutSec 180 -Uri "https://go.microsoft.com/fwlink/?linkid=2099616" -OutFile $archive
        $bilan["ADMX Edge"] = "OK (C:\lab\admx)"
    } catch {
        $bilan["ADMX Edge"] = "ÉCHEC : téléchargez « Microsoft Edge policy templates » dans C:\lab\admx"
    }
}

# --- Bilan ----------------------------------------------------------------------------
Write-Host "`n=== Bilan DC01 ===" -ForegroundColor Cyan
foreach ($e in $bilan.GetEnumerator()) {
    $couleur = if ($e.Value -like "ÉCHEC*") { "Red" } else { "Green" }
    Write-Host ("{0,-22} {1}" -f $e.Key, $e.Value) -ForegroundColor $couleur
}
