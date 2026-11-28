<#
creer-groupes.ps1 - crée (ou retrouve) les groupes cloud de Brumea et leurs membres attribués.
Relançable sans risque : un groupe existant est retrouvé par son nom, un membre déjà présent n'est pas rajouté.

  SG-Comptables        sécurité, attribué      recrues du service Comptabilite
  Equipe-Lorient       Microsoft 365, attribué recrues du cabinet de Lorient
  SG-SSPR-Pilote       sécurité, attribué      recrues du cabinet de Rennes (pilote SSPR)
  DYN-Paie             sécurité, dynamique     user.department -eq "Paie"
  DYN-Tous-Comptables  sécurité, dynamique     user.jobTitle -contains "omptable"
  LIC-Entra-P2         sécurité, dynamique     tous les membres actifs (licence par groupe)

Prérequis (PowerShell 7) :
  Connect-MgGraph -TenantId $Tenant -Scopes "Group.ReadWrite.All","User.Read.All","Organization.Read.All","LicenseAssignment.ReadWrite.All"
  (LicenseAssignment.ReadWrite.All et Organization.Read.All ne servent qu'avec -AttribuerLicence)

Usage :
  .\scripts\creer-groupes.ps1 -Domaine $Domaine
  .\scripts\creer-groupes.ps1 -Domaine $Domaine -AttribuerLicence     # ajoute la licence Entra ID P2 au groupe LIC-Entra-P2
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Domaine,
    [string] $Fichier = "$PSScriptRoot\..\donnees\recrues-saison.csv",
    [switch] $AttribuerLicence,
    [string] $Licence = "AAD_PREMIUM_P2"
)
$ErrorActionPreference = "Stop"
if (-not (Get-MgContext)) { throw "Pas de session Microsoft Graph : lancez d'abord Connect-MgGraph." }

# Même règle d'alias que creer-recrues.ps1
function ConvertTo-Alias([string] $Prenom, [string] $Nom) {
    $texte = ("{0}.{1}" -f $Prenom.Substring(0, 1), $Nom).ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD)
    $sansAccents = -join ($texte.ToCharArray() | Where-Object {
            [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne [Globalization.UnicodeCategory]::NonSpacingMark
        })
    $sansAccents -replace "[^a-z0-9.\-]", ""
}

$definitions = @(
    @{ Nom = "SG-Comptables";       Type = "Securite";  Description = "Comptables et assistants comptables (attribué)" }
    @{ Nom = "Equipe-Lorient";      Type = "M365";      Description = "Équipe du cabinet de Lorient" }
    @{ Nom = "SG-SSPR-Pilote";      Type = "Securite";  Description = "Pilote de la réinitialisation du mot de passe en libre-service" }
    @{ Nom = "DYN-Paie";            Type = "Dynamique"; Description = "Service Paie (dynamique)";                 Regle = 'user.department -eq "Paie"' }
    @{ Nom = "DYN-Tous-Comptables"; Type = "Dynamique"; Description = "Tous les postes comptables (dynamique)";   Regle = 'user.jobTitle -contains "omptable"' }
    @{ Nom = "LIC-Entra-P2";        Type = "Dynamique"; Description = "Licence Microsoft Entra ID P2 par groupe"; Regle = '(user.accountEnabled -eq true) -and (user.userType -eq "Member")' }
)

# Membres des groupes attribués, calculés depuis le fichier RH
$recrues = Import-Csv -Path $Fichier -Encoding UTF8 | ForEach-Object {
    $_ | Add-Member -NotePropertyName UPN -NotePropertyValue ("{0}@{1}" -f (ConvertTo-Alias $_.prenom $_.nom), $Domaine) -PassThru
}
$membresVoulus = @{
    "SG-Comptables"  = @($recrues | Where-Object service -eq "Comptabilite" | ForEach-Object UPN)
    "Equipe-Lorient" = @($recrues | Where-Object cabinet -eq "Lorient" | ForEach-Object UPN)
    "SG-SSPR-Pilote" = @($recrues | Where-Object cabinet -eq "Rennes" | ForEach-Object UPN)
}

function Assurer-Groupe($def) {
    $groupe = Get-MgGroup -Filter "displayName eq '$($def.Nom)'" -Property Id, DisplayName, GroupTypes, MembershipRule -Top 1
    if ($groupe) { return @{ Groupe = $groupe; Etat = "existe déjà" } }

    $alias = $def.Nom.ToLowerInvariant()
    switch ($def.Type) {
        "Securite" {
            $groupe = New-MgGroup -DisplayName $def.Nom -Description $def.Description -MailNickname $alias `
                -SecurityEnabled -MailEnabled:$false
        }
        "M365" {
            $groupe = New-MgGroup -DisplayName $def.Nom -Description $def.Description -MailNickname $alias `
                -GroupTypes "Unified" -MailEnabled -SecurityEnabled:$false -Visibility "Private"
        }
        "Dynamique" {
            $groupe = New-MgGroup -DisplayName $def.Nom -Description $def.Description -MailNickname $alias `
                -SecurityEnabled -MailEnabled:$false -GroupTypes "DynamicMembership" `
                -MembershipRule $def.Regle -MembershipRuleProcessingState "On"
        }
    }
    @{ Groupe = $groupe; Etat = "créé" }
}

$bilan = foreach ($def in $definitions) {
    $r = Assurer-Groupe $def
    $ajoutes = 0
    $introuvables = @()
    if ($membresVoulus.ContainsKey($def.Nom)) {
        $actuels = @(Get-MgGroupMember -GroupId $r.Groupe.Id -All | ForEach-Object Id)
        foreach ($upn in $membresVoulus[$def.Nom]) {
            $u = Get-MgUser -Filter "userPrincipalName eq '$upn'" -Property Id -ErrorAction SilentlyContinue
            if (-not $u) { $introuvables += $upn; continue }
            if ($actuels -notcontains $u.Id) {
                New-MgGroupMember -GroupId $r.Groupe.Id -DirectoryObjectId $u.Id
                $ajoutes++
            }
        }
    }
    [pscustomobject]@{
        Groupe       = $def.Nom
        Type         = $def.Type
        Etat         = $r.Etat
        Ajoutes      = $ajoutes
        Introuvables = ($introuvables -join ", ")
        Regle        = $def.Regle
    }
}
$bilan | Format-Table Groupe, Type, Etat, Ajoutes, Introuvables -AutoSize

if (@($bilan | Where-Object Introuvables).Count) {
    Write-Host "Des recrues sont introuvables : lancez d'abord scripts\creer-recrues.ps1." -ForegroundColor Yellow
}

if ($AttribuerLicence) {
    $sku = Get-MgSubscribedSku -All | Where-Object SkuPartNumber -eq $Licence
    if (-not $sku) { throw "Licence $Licence absente du tenant (Get-MgSubscribedSku)." }
    $lic = Get-MgGroup -Filter "displayName eq 'LIC-Entra-P2'" -Property Id, AssignedLicenses -Top 1
    if ($lic.AssignedLicenses.SkuId -contains $sku.SkuId) {
        Write-Host "Licence $Licence déjà attribuée au groupe LIC-Entra-P2." -ForegroundColor Green
    } else {
        $null = Set-MgGroupLicense -GroupId $lic.Id -AddLicenses @(@{ SkuId = $sku.SkuId }) -RemoveLicenses @()
        Write-Host "Licence $Licence attribuée au groupe LIC-Entra-P2 (traitement en arrière-plan, quelques minutes)." -ForegroundColor Green
    }
}

Write-Host "Groupes dynamiques : la première évaluation des membres prend de quelques minutes à plus d'une heure." -ForegroundColor Cyan
