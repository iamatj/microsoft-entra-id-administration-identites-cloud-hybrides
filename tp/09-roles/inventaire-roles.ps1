<#
inventaire-roles.ps1 - inventaire des attributions actives de rôles Microsoft Entra :
qui a quel rôle, sur quelle portée (tout le tenant, une unité administrative), rôle intégré ou personnalisé.
Avertit s'il y a trop d'administrateurs généraux.

SQUELETTE DU TP 09 : complétez les deux TODO, puis copiez-le dans scripts\.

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

# Tables de correspondance : identifiant -> définition de rôle, portée -> nom d'unité administrative (fourni)
$definitions = @{}
Get-MgRoleManagementDirectoryRoleDefinition -All | ForEach-Object { $definitions[$_.Id] = $_ }
$unites = @{}
Get-MgDirectoryAdministrativeUnit -All | ForEach-Object { $unites["/administrativeUnits/$($_.Id)"] = $_.DisplayName }

$attributions = @(Get-MgRoleManagementDirectoryRoleAssignment -All -ExpandProperty Principal)

$lignes = foreach ($a in $attributions) {
    $p = $a.Principal.AdditionalProperties
    $def = $definitions[$a.RoleDefinitionId]

    # TODO 1 : $portee = "Tenant" si $a.DirectoryScopeId vaut "/",
    #          sinon le nom de l'unité administrative si $unites contient la clé $a.DirectoryScopeId,
    #          sinon $a.DirectoryScopeId tel quel (portée sur une application, par exemple).
    throw "TODO 1 : calculer la portée lisible de $($a.DirectoryScopeId)"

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

# TODO 2 : $nbGA = nombre d'attributions de $attributions dont RoleDefinitionId vaut $GA ;
#          si $nbGA dépasse $MaxAdminsGeneraux, afficher en jaune
#          "Administrateurs généraux : <n> (plus de <max> : à réduire)", sinon en vert "Administrateurs généraux : <n>".
throw "TODO 2 : compter les administrateurs généraux et avertir au-delà de $MaxAdminsGeneraux"

if ($Csv) {
    $lignes | Export-Csv -Path $Csv -NoTypeInformation -Encoding utf8 -Delimiter ";"
    Write-Host "Export : $Csv" -ForegroundColor Green
}
if ($PassThru) { $lignes }
