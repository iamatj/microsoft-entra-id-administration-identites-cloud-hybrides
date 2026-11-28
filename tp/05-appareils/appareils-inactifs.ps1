<#
appareils-inactifs.ps1 - liste les appareils Entra ID sans connexion depuis N jours (ou jamais),
et peut les désactiver (-Desactiver), avec simulation possible (-WhatIf).

Les appareils joints hybrides (TrustType = ServerAd) sont synchronisés depuis l'AD : on ne peut pas
les désactiver dans le cloud. Le script les signale « à traiter dans l'AD » au lieu d'échouer.

SQUELETTE DU TP 05 : copiez-le dans scripts\, puis remplacez chaque  throw "TODO : …"  par le code demandé.

Prérequis (PowerShell 7) :
  Connect-MgGraph -TenantId $Tenant -Scopes "Device.Read.All"                                  # liste seule
  Connect-MgGraph -TenantId $Tenant -Scopes "Device.Read.All","Directory.AccessAsUser.All"     # avec -Desactiver

Usage :
  .\scripts\appareils-inactifs.ps1
  .\scripts\appareils-inactifs.ps1 -Jours 30
  .\scripts\appareils-inactifs.ps1 -Jours 30 -Desactiver -WhatIf
  .\scripts\appareils-inactifs.ps1 -Jours 30 -Desactiver
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [int] $Jours = 90,
    [switch] $Desactiver,
    [string] $Sortie = (Join-Path ([Environment]::GetFolderPath("MyDocuments")) ("appareils-inactifs-{0}.csv" -f (Get-Date -Format "yyyyMMdd")))
)
$ErrorActionPreference = "Stop"
if (-not (Get-MgContext)) { throw "Pas de session Microsoft Graph : lancez d'abord Connect-MgGraph." }

$limite = (Get-Date).ToUniversalTime().AddDays(-$Jours)
$types = @{ "Workplace" = "inscrit"; "AzureAd" = "joint"; "ServerAd" = "joint hybride" }

# TODO : récupérer TOUS les appareils avec Get-MgDevice, en demandant les attributs Id, DeviceId, DisplayName,
#        OperatingSystem, OperatingSystemVersion, TrustType, AccountEnabled, ApproximateLastSignInDateTime,
#        RegistrationDateTime, OnPremisesSyncEnabled
throw "TODO : remplir `$appareils avec Get-MgDevice"

$inactifs = foreach ($a in $appareils) {
    $derniere = $a.ApproximateLastSignInDateTime
    # TODO : passer à l'appareil suivant (continue) s'il s'est connecté après $limite ;
    #        un appareil sans date de connexion ($derniere vide) est inactif
    throw "TODO : écarter les appareils actifs"
    $type = $types["$($a.TrustType)"]
    if (-not $type) { $type = "inconnu" }
    [pscustomobject]@{
        Nom              = $a.DisplayName
        Type             = $type
        Systeme          = "{0} {1}" -f $a.OperatingSystem, $a.OperatingSystemVersion
        Active           = $a.AccountEnabled
        DerniereConnexion = if ($derniere) { $derniere.ToString("yyyy-MM-dd") } else { "jamais" }
        Inscrit          = if ($a.RegistrationDateTime) { $a.RegistrationDateTime.ToString("yyyy-MM-dd") } else { "" }
        Synchronise      = [bool]$a.OnPremisesSyncEnabled
        Id               = $a.Id
    }
}
$inactifs = @($inactifs | Sort-Object DerniereConnexion, Nom)

Write-Host ("{0} appareil(s) au total, {1} sans connexion depuis {2} jours (avant le {3:yyyy-MM-dd})." -f @($appareils).Count, $inactifs.Count, $Jours, $limite)
$inactifs | Format-Table Nom, Type, Systeme, Active, DerniereConnexion, Inscrit, Synchronise -AutoSize
if ($inactifs.Count) {
    $inactifs | Export-Csv -Path $Sortie -NoTypeInformation -Encoding utf8
    Write-Host "Liste enregistrée : $Sortie"
}

if ($Desactiver) {
    foreach ($i in $inactifs | Where-Object Active) {
        if ($i.Synchronise) {
            Write-Host ("{0} : joint hybride, synchronisé depuis l'AD : désactivez l'objet ordinateur dans l'AD (Disable-ADAccount)." -f $i.Nom) -ForegroundColor Yellow
            continue
        }
        if ($PSCmdlet.ShouldProcess($i.Nom, "Désactiver l'appareil")) {
            # TODO : désactiver l'appareil $i.Id avec Update-MgDevice (-AccountEnabled:$false)
            throw "TODO : désactiver l'appareil"
            Write-Host ("{0} : désactivé." -f $i.Nom) -ForegroundColor Green
        }
    }
}
