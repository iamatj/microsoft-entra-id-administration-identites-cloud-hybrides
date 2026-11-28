<#
inventaire-tenant.ps1 - inventaire du tenant Brumea pour l'assureur : domaines, licences, comptes, groupes,
administrateurs généraux. Ne modifie rien.

SQUELETTE DU TP 00 : copiez-le dans scripts\, puis remplacez chaque  throw "TODO : …"  par le code demandé.

Prérequis (PowerShell 7, session Graph déjà ouverte) :
  Connect-MgGraph -TenantId $Tenant -Scopes "User.Read.All","Group.Read.All","Organization.Read.All","Domain.Read.All","RoleManagement.Read.Directory"

Usage :
  .\scripts\inventaire-tenant.ps1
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
# TODO : récupérer toutes les licences du tenant dans $skus (une seule cmdlet, vue à l'étape 3)
throw "TODO : remplir `$skus avec la cmdlet qui liste les licences du tenant"
$texteLicences = ($skus | ForEach-Object {
        "{0} {1}/{2}" -f $_.SkuPartNumber, $_.ConsumedUnits, $_.PrepaidUnits.Enabled
    }) -join ", "

# 3. Utilisateurs : membres, invités, synchronisés, désactivés
# TODO : récupérer TOUS les utilisateurs avec les attributs Id, DisplayName, UserPrincipalName, UserType,
#        AccountEnabled, OnPremisesSyncEnabled (attention à -All et à -Property)
throw "TODO : remplir `$utilisateurs avec Get-MgUser (-All et -Property)"
$membres = @($utilisateurs | Where-Object UserType -eq "Member")
# TODO : compter les invités, les comptes synchronisés et les comptes désactivés, sur le modèle de $membres
throw "TODO : remplir `$invites, `$synchro et `$desactives"

# 4. Groupes
$groupes = @(Get-MgGroup -All -Property Id, DisplayName, GroupTypes, SecurityEnabled)

# 5. Administrateurs généraux (modèle de rôle 62e90394-…, identique dans tous les tenants)
# TODO : récupérer le rôle d'annuaire dans $roleAG, puis ses membres dans $admins (une liste d'UPN)
throw "TODO : remplir `$roleAG et `$admins (Get-MgDirectoryRole, Get-MgDirectoryRoleMember)"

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
