<#
inventaire-roles.ps1 - inventaire des attributions actives de rôles Microsoft Entra :
qui a quel rôle, sur quelle portée (tout le tenant, une unité administrative), rôle intégré ou personnalisé.
Avertit s'il y a trop d'administrateurs généraux.

  .\scripts\inventaire-roles.ps1
  .\scripts\inventaire-roles.ps1 -Csv $HOME\roles.csv
  .\scripts\inventaire-roles.ps1 -PassThru | Where-Object Portee -ne "Tenant"

Prérequis : module Microsoft.Graph ; droits RoleManagement.Read.Directory, Directory.Read.All
(le script se connecte s'il ne l'est pas déjà).
Limite : seules les attributions ACTIVES sont listées (permanentes ou activées par PIM).
#>
param(
    [string] $Csv,
    [string] $Tenant,
    [int] $MaxAdminsGeneraux = 4,
    [switch] $PassThru          # renvoie aussi les lignes (pour un pipeline)
)
$ErrorActionPreference = "Stop"

if (-not (Get-MgContext)) {
    $connexion = @{ Scopes = "RoleManagement.Read.Directory", "Directory.Read.All"; NoWelcome = $true }
    if ($Tenant) { $connexion.TenantId = $Tenant }
    Connect-MgGraph @connexion
}

$GA = "62e90394-69f5-4237-9190-012177145e10"     # Administrateur général (Global Administrator)

# Tables de correspondance : identifiant -> définition de rôle, portée -> nom d'unité administrative
$definitions = @{}
Get-MgRoleManagementDirectoryRoleDefinition -All | ForEach-Object { $definitions[$_.Id] = $_ }
$unites = @{}
Get-MgDirectoryAdministrativeUnit -All | ForEach-Object { $unites["/administrativeUnits/$($_.Id)"] = $_.DisplayName }

$attributions = @(Get-MgRoleManagementDirectoryRoleAssignment -All -ExpandProperty Principal)

$lignes = foreach ($a in $attributions) {
    $p = $a.Principal.AdditionalProperties
    $def = $definitions[$a.RoleDefinitionId]

    # Portée lisible
    if ($a.DirectoryScopeId -eq "/") { $portee = "Tenant" }
    elseif ($unites.ContainsKey($a.DirectoryScopeId)) { $portee = $unites[$a.DirectoryScopeId] }
    else { $portee = $a.DirectoryScopeId }

    $nom = if ($p.userPrincipalName) { $p.userPrincipalName } else { $p.displayName }
    [pscustomobject]@{
        Role      = if ($def) { $def.DisplayName } else { $a.RoleDefinitionId }
        Principal = $nom
        Type      = "$($p.'@odata.type')" -replace "#microsoft.graph.", ""
        Portee    = $portee
        Integre   = if ($def) { [bool] $def.IsBuiltIn } else { $null }
    }
}
$lignes = @($lignes | Sort-Object Role, Principal)

Write-Host "`n=== Attributions actives de rôles : $($lignes.Count) ===" -ForegroundColor Cyan
$lignes | Format-Table Role, Principal, Type, Portee, Integre -AutoSize

# Les administrateurs généraux
$nbGA = @($attributions | Where-Object RoleDefinitionId -eq $GA).Count
if ($nbGA -gt $MaxAdminsGeneraux) {
    Write-Host "Administrateurs généraux : $nbGA (plus de $MaxAdminsGeneraux : à réduire)" -ForegroundColor Yellow
} else {
    Write-Host "Administrateurs généraux : $nbGA" -ForegroundColor Green
}

if ($Csv) {
    $lignes | Export-Csv -Path $Csv -NoTypeInformation -Encoding utf8 -Delimiter ";"
    Write-Host "Export : $Csv" -ForegroundColor Green
}
if ($PassThru) { $lignes }
