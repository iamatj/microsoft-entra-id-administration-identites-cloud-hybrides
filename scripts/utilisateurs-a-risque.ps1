<#
utilisateurs-a-risque.ps1 - liste les utilisateurs à risque (Entra ID Protection) avec leurs dernières détections,
puis résume les détections des derniers jours par type.

  .\scripts\utilisateurs-a-risque.ps1
  .\scripts\utilisateurs-a-risque.ps1 -Jours 30 -Csv $HOME\risques.csv

Prérequis : licence Microsoft Entra ID P2 ; module Microsoft.Graph ;
droits IdentityRiskyUser.Read.All et IdentityRiskEvent.Read.All (le script se connecte s'il ne l'est pas déjà).
#>
param(
    [int] $Jours = 7,
    [string] $Csv,
    [string] $Tenant
)
$ErrorActionPreference = "Stop"

if (-not (Get-MgContext)) {
    $connexion = @{ Scopes = "IdentityRiskyUser.Read.All", "IdentityRiskEvent.Read.All"; NoWelcome = $true }
    if ($Tenant) { $connexion.TenantId = $Tenant }
    Connect-MgGraph @connexion
}

$ordre = @{ high = 0; medium = 1; low = 2; none = 3; hidden = 4 }

# 1. Utilisateurs encore à risque (les risques corrigés ou ignorés ne nous intéressent plus)
$aRisque = @(Get-MgRiskyUser -All | Where-Object { $_.RiskState -in "atRisk", "confirmedCompromised" })

$lignes = foreach ($u in $aRisque) {
    # 2. Ses détections, de la plus récente à la plus ancienne
    $detections = @(Get-MgRiskDetection -All -Filter "userId eq '$($u.Id)'" | Sort-Object DetectedDateTime -Descending)
    $derniere = $detections | Select-Object -First 1
    [pscustomobject]@{
        Utilisateur = $u.UserPrincipalName
        Niveau      = $u.RiskLevel
        Etat        = $u.RiskState
        Detail      = $u.RiskDetail
        MisAJour    = $u.RiskLastUpdatedDateTime
        Detections  = (@($detections.RiskEventType) | Select-Object -Unique) -join ", "
        DerniereIP  = $derniere.IPAddress
        Pays        = $derniere.Location.CountryOrRegion
    }
}
$lignes = @($lignes | Sort-Object { $ordre["$($_.Niveau)"] }, Utilisateur)

Write-Host "`n=== Utilisateurs à risque : $($lignes.Count) ===" -ForegroundColor Cyan
if ($lignes.Count) { $lignes | Format-Table Utilisateur, Niveau, Etat, Detections, DerniereIP, Pays -AutoSize }
else { Write-Host "Aucun utilisateur à risque." -ForegroundColor Green }

# 3. Résumé des détections récentes, tous utilisateurs confondus
$depuis = (Get-Date).ToUniversalTime().AddDays(-$Jours)
$recentes = @(Get-MgRiskDetection -All | Where-Object { $_.DetectedDateTime -ge $depuis })
Write-Host "=== Détections des $Jours derniers jours : $($recentes.Count) ===" -ForegroundColor Cyan
if ($recentes.Count) {
    $recentes | Group-Object RiskEventType | Sort-Object Count -Descending |
        Select-Object @{ n = "Type"; e = { $_.Name } }, @{ n = "Nombre"; e = { $_.Count } },
                      @{ n = "Utilisateurs"; e = { (@($_.Group.UserPrincipalName) | Select-Object -Unique) -join ", " } } |
        Format-Table -AutoSize
}

if ($Csv) {
    $lignes | Export-Csv -Path $Csv -NoTypeInformation -Encoding utf8 -Delimiter ";"
    Write-Host "Export : $Csv" -ForegroundColor Green
}
