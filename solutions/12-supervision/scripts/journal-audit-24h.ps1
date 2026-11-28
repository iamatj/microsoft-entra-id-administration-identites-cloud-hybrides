<#
journal-audit-24h.ps1 - résumé du journal d'audit Entra ID des dernières heures :
activités les plus fréquentes, puis événements sensibles (suppressions, restaurations, rôles, stratégies,
mots de passe) avec leur acteur et leur cible.

  .\scripts\journal-audit-24h.ps1
  .\scripts\journal-audit-24h.ps1 -Heures 4 -Csv $HOME\audit.csv

Prérequis : licence Microsoft Entra ID P1 ou P2 (lecture du journal par l'API) ; module Microsoft.Graph ;
droit AuditLog.Read.All (le script se connecte s'il ne l'est pas déjà).
Les événements apparaissent dans le journal avec quelques minutes de retard.
#>
param(
    [int] $Heures = 24,
    [string] $Csv,
    [string] $Tenant
)
$ErrorActionPreference = "Stop"

if (-not (Get-MgContext)) {
    $connexion = @{ Scopes = "AuditLog.Read.All", "Directory.Read.All"; NoWelcome = $true }
    if ($Tenant) { $connexion.TenantId = $Tenant }
    Connect-MgGraph @connexion
}

# Activités jugées sensibles (expression régulière sur le nom de l'activité, en anglais dans l'API)
$motif = "Delete|Restore|Hard delete|role|policy|Reset password|Change user password|Consent|credentials|Disable account"

$depuis = (Get-Date).ToUniversalTime().AddHours(-$Heures).ToString("yyyy-MM-ddTHH:mm:ssZ")
$evenements = @(Get-MgAuditLogDirectoryAudit -All -Filter "activityDateTime ge $depuis")

$lignes = @(foreach ($e in $evenements) {
    # Acteur : un utilisateur, sinon une application (synchronisation, PIM, service Microsoft)
    if ($e.InitiatedBy.User.UserPrincipalName) { $par = $e.InitiatedBy.User.UserPrincipalName }
    elseif ($e.InitiatedBy.App.DisplayName) { $par = $e.InitiatedBy.App.DisplayName }
    else { $par = "?" }

    $cibles = @($e.TargetResources | ForEach-Object { if ($_.UserPrincipalName) { $_.UserPrincipalName } else { $_.DisplayName } } |
        Where-Object { $_ })
    [pscustomobject]@{
        Date      = $e.ActivityDateTime.ToLocalTime()
        Categorie = $e.Category
        Activite  = $e.ActivityDisplayName
        Par       = $par
        Cible     = $cibles -join ", "
        Resultat  = $e.Result
    }
})

Write-Host "`n=== Journal d'audit : $($lignes.Count) événement(s) depuis $Heures h ===" -ForegroundColor Cyan
$lignes | Group-Object Categorie, Activite | Sort-Object Count -Descending | Select-Object -First 15 |
    Select-Object @{ n = "Nombre"; e = { $_.Count } }, @{ n = "Categorie / activite"; e = { $_.Name } } |
    Format-Table -AutoSize

# Événements sensibles
$sensibles = @($lignes | Where-Object { $_.Activite -match $motif } | Sort-Object Date)
Write-Host "=== Événements sensibles : $($sensibles.Count) ===" -ForegroundColor Yellow
if ($sensibles.Count) {
    $sensibles | Format-Table Date, Activite, Par, Cible, Resultat -AutoSize | Out-String -Width 200 |
        Write-Host -ForegroundColor Yellow
}

if ($Csv) {
    $lignes | Export-Csv -Path $Csv -NoTypeInformation -Encoding utf8 -Delimiter ";"
    Write-Host "Export : $Csv" -ForegroundColor Green
}
