<#
inventaire-tenant.ps1 - inventaire du tenant Brumea pour l'assureur : domaines, licences, comptes, groupes,
administrateurs généraux. Ne modifie rien.

Prérequis (PowerShell 7, session Graph déjà ouverte) :
  Connect-MgGraph -TenantId $Tenant -Scopes "User.Read.All","Group.Read.All","Organization.Read.All","Domain.Read.All","RoleManagement.Read.Directory"

Usage :
  .\scripts\inventaire-tenant.ps1
  .\scripts\inventaire-tenant.ps1 -Sortie C:\Brumea\inventaire.txt
  $inventaire = .\scripts\inventaire-tenant.ps1 -PassThru
#>
[CmdletBinding()]
param(
    [string] $Sortie = (Join-Path ([Environment]::GetFolderPath("MyDocuments")) ("inventaire-tenant-{0}.txt" -f (Get-Date -Format "yyyyMMdd"))),
    [switch] $PassThru      # renvoie aussi un objet, pour d'autres scripts
)
$ErrorActionPreference = "Stop"

# 0. Une session Graph doit être ouverte : le script ne se connecte pas lui-même
$contexte = Get-MgContext
if (-not $contexte) {
    throw "Pas de session Microsoft Graph : lancez d'abord Connect-MgGraph (voir l'énoncé du TP 00)."
}

# 1. Organisation et domaines
$org = Get-MgOrganization | Select-Object -First 1
$domaines = Get-MgDomain -All | Sort-Object -Property IsDefault -Descending
$texteDomaines = ($domaines | ForEach-Object {
        $etat = @()
        if ($_.IsDefault) { $etat += "principal" }
        if (-not $_.IsVerified) { $etat += "non vérifié" }
        if ($etat) { "{0} ({1})" -f $_.Id, ($etat -join ", ") } else { $_.Id }
    }) -join ", "

# 2. Licences : nom technique, utilisées / total
$skus = Get-MgSubscribedSku -All
$texteLicences = ($skus | ForEach-Object {
        "{0} {1}/{2}" -f $_.SkuPartNumber, $_.ConsumedUnits, $_.PrepaidUnits.Enabled
    }) -join ", "

# 3. Utilisateurs : membres, invités, synchronisés, désactivés
$utilisateurs = Get-MgUser -All -Property Id, DisplayName, UserPrincipalName, UserType, AccountEnabled, OnPremisesSyncEnabled
$membres = @($utilisateurs | Where-Object UserType -eq "Member")
$invites = @($utilisateurs | Where-Object UserType -eq "Guest")
$synchro = @($utilisateurs | Where-Object OnPremisesSyncEnabled)
$desactives = @($utilisateurs | Where-Object { -not $_.AccountEnabled })

# 4. Groupes
$groupes = @(Get-MgGroup -All -Property Id, DisplayName, GroupTypes, SecurityEnabled)

# 5. Administrateurs généraux (modèle de rôle 62e90394-…, identique dans tous les tenants)
$roleAG = Get-MgDirectoryRole -Filter "roleTemplateId eq '62e90394-69f5-4237-9190-012177145e10'"
$admins = @()
if ($roleAG) {
    $admins = @(Get-MgDirectoryRoleMember -DirectoryRoleId $roleAG.Id -All | ForEach-Object {
            if ($_.AdditionalProperties.userPrincipalName) { $_.AdditionalProperties.userPrincipalName }
            else { "{0} ({1})" -f $_.AdditionalProperties.displayName, $_.AdditionalProperties.'@odata.type' }
        })
}

# 6. Rapport
$lignes = @(
    "=== Inventaire du tenant {0} ({1}) ===" -f $org.DisplayName, $org.Id
    "Date                : {0:yyyy-MM-dd HH:mm}" -f (Get-Date)
    "Compte              : {0}" -f $contexte.Account
    "Domaines            : $texteDomaines"
    "Licences            : $texteLicences"
    "Utilisateurs        : {0} membres, {1} invité(s), {2} synchronisé(s), {3} désactivé(s)" -f $membres.Count, $invites.Count, $synchro.Count, $desactives.Count
    "Groupes             : {0}" -f $groupes.Count
    "Administrateurs gén.: {0}" -f ($admins -join ", ")
    ""
    "--- Détail des comptes ---"
    ($utilisateurs | Sort-Object UserType, UserPrincipalName |
        Format-Table UserPrincipalName, UserType, AccountEnabled, OnPremisesSyncEnabled -AutoSize | Out-String).TrimEnd()
)
$lignes | Set-Content -Path $Sortie -Encoding utf8
$lignes[0..7] | ForEach-Object { Write-Host $_ }
Write-Host ("Rapport enregistré  : {0}" -f $Sortie) -ForegroundColor Green

# Avec -PassThru, renvoie aussi un objet
if (-not $PassThru) { return }
[pscustomobject]@{
    Tenant              = $org.DisplayName
    TenantId            = $org.Id
    Domaines            = @($domaines.Id)
    Licences            = @($skus.SkuPartNumber)
    Membres             = $membres.Count
    Invites             = $invites.Count
    Synchronises        = $synchro.Count
    Groupes             = $groupes.Count
    AdministrateursGeneraux = $admins
}
