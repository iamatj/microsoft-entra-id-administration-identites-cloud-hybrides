# creer-recrues.ps1 - création des comptes des recrues de la saison fiscale
# Écrit par le prestataire en 2025. « Ça marchait sur l'ancien tenant. »
#
# Usage : pwsh .\scripts\creer-recrues.ps1 -Tenant brumea01.onmicrosoft.com
# Prérequis : Connect-MgGraph -TenantId $Tenant -Scopes "User.ReadWrite.All","Organization.Read.All"

param(
    [Parameter(Mandatory)] [string] $Tenant,
    [string] $Fichier = "$PSScriptRoot\..\donnees\recrues-saison.csv"
)

$recrues = Import-Csv -Path $Fichier -Encoding UTF8

# Licence attribuée à la main, compte par compte
$sku = Get-MgSubscribedSku | Select-Object -First 1

foreach ($r in $recrues) {
    $alias = ("{0}.{1}" -f $r.prenom.Substring(0, 1), $r.nom).ToLower() -replace ' ', ''
    $upn = "$alias@brumea.local"

    $compte = New-MgUser -DisplayName "$($r.prenom) $($r.nom)" `
        -GivenName $r.prenom -Surname $r.nom `
        -UserPrincipalName $upn -MailNickname $alias `
        -Department $r.service -JobTitle $r.fonction -OfficeLocation $r.cabinet `
        -AccountEnabled `
        -PasswordProfile @{ Password = "Bienvenue2026!"; ForceChangePasswordNextSignIn = $false }

    Set-MgUserLicense -UserId $compte.Id -AddLicenses @(@{ SkuId = $sku.SkuId }) -RemoveLicenses @()
    Write-Host "Créé : $upn"
}
