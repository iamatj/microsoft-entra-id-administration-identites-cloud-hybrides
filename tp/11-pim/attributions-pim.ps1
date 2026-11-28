<#
attributions-pim.ps1 - état PIM des rôles Microsoft Entra : attributions éligibles, actives permanentes,
actives temporaires et activées (juste-à-temps), avec la portée et la date de fin.

SQUELETTE DU TP 11 : complétez les deux TODO, puis copiez-le dans scripts\.

  .\scripts\attributions-pim.ps1
  .\scripts\attributions-pim.ps1 -Csv $HOME\pim.csv

Prérequis : licence Microsoft Entra ID P2 ; module Microsoft.Graph ;
droits RoleEligibilitySchedule.Read.Directory, RoleAssignmentSchedule.Read.Directory, RoleManagement.Read.Directory,
Directory.Read.All (le script se connecte s'il ne l'est pas déjà).
#>
param(
    [string] $Csv,
    [string] $Tenant
)
$ErrorActionPreference = "Stop"

if (-not (Get-MgContext)) {
    $connexion = @{ Scopes = "RoleEligibilitySchedule.Read.Directory", "RoleAssignmentSchedule.Read.Directory",
                             "RoleManagement.Read.Directory", "Directory.Read.All"; NoWelcome = $true }
    if ($Tenant) { $connexion.TenantId = $Tenant }
    Connect-MgGraph @connexion
}

# Tables de correspondance : définitions de rôles, unités administratives
$definitions = @{}
Get-MgRoleManagementDirectoryRoleDefinition -All | ForEach-Object { $definitions[$_.Id] = $_.DisplayName }
$unites = @{}
Get-MgDirectoryAdministrativeUnit -All | ForEach-Object { $unites["/administrativeUnits/$($_.Id)"] = $_.DisplayName }

function Portee([string] $scope) {
    if ($scope -eq "/") { "Tenant" }
    elseif ($unites.ContainsKey($scope)) { $unites[$scope] }
    else { $scope }
}
function Nom($principal) {
    $p = $principal.AdditionalProperties
    if ($p.userPrincipalName) { $p.userPrincipalName } else { $p.displayName }
}
function Role([string] $id) {
    if ($definitions.ContainsKey($id)) { $definitions[$id] } else { $id }
}

# 1. Attributions éligibles (planifications d'éligibilité)
# TODO 1 : $eligibles = toutes les planifications d'éligibilité, avec le principal développé :
#          Get-MgRoleManagementDirectoryRoleEligibilitySchedule -All -ExpandProperty Principal (entouré de @( )).
throw "TODO 1 : lire les attributions éligibles (Get-MgRoleManagementDirectoryRoleEligibilitySchedule)"
$lignes = @(foreach ($e in $eligibles) {
    $fin = $e.ScheduleInfo.Expiration.EndDateTime
    [pscustomobject]@{
        Role      = Role $e.RoleDefinitionId
        Principal = Nom $e.Principal
        Etat      = "Éligible"
        Portee    = Portee $e.DirectoryScopeId
        Fin       = if ($fin) { $fin } else { "permanente" }
    }
})

# 2. Attributions actives (instances : permanentes, temporaires, ou activées par PIM)
$actives = @(Get-MgRoleManagementDirectoryRoleAssignmentScheduleInstance -All -ExpandProperty Principal)
$lignes += @(foreach ($a in $actives) {
    # TODO 2 : $etat = "Activé (PIM)" si $a.AssignmentType vaut "Activated",
    #          "Actif permanent" si $a.EndDateTime est vide, sinon "Actif (temporaire)".
    throw "TODO 2 : calculer l'état de l'attribution active ($($a.AssignmentType))"
    [pscustomobject]@{
        Role      = Role $a.RoleDefinitionId
        Principal = Nom $a.Principal
        Etat      = $etat
        Portee    = Portee $a.DirectoryScopeId
        Fin       = if ($a.EndDateTime) { $a.EndDateTime } else { "permanente" }
    }
})

$lignes = @($lignes | Sort-Object Role, Etat, Principal)
Write-Host "`n=== Attributions de rôles (PIM) : $($lignes.Count) ===" -ForegroundColor Cyan
$lignes | Format-Table Role, Principal, Etat, Portee, Fin -AutoSize

Write-Host "=== Par état ===" -ForegroundColor Cyan
$lignes | Group-Object Etat | Sort-Object Name |
    Select-Object @{ n = "Etat"; e = { $_.Name } }, @{ n = "Nombre"; e = { $_.Count } } | Format-Table -AutoSize

if ($Csv) {
    $lignes | Export-Csv -Path $Csv -NoTypeInformation -Encoding utf8 -Delimiter ";"
    Write-Host "Export : $Csv" -ForegroundColor Green
}
