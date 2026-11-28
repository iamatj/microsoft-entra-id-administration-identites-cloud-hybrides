<#
creer-recrues.ps1 - création des comptes cloud des recrues de la saison fiscale (donnees/recrues-saison.csv).
Version corrigée au TP 02.

Ce qui a changé par rapport à la version du prestataire :
  - UPN sur le domaine vérifié du tenant (-Domaine), plus sur brumea.local (non routable) ;
  - alias sans accents ni espaces (Quéré -> m.quere, Le Gall -> h.legall) ;
  - UsageLocation (pays d'utilisation) renseigné : FR par défaut ;
  - plus aucune licence attribuée à la main : la licence vient du groupe LIC-Entra-P2 ;
  - mot de passe temporaire aléatoire, changement obligatoire à la première connexion ;
  - relançable sans risque : un compte qui existe déjà est signalé, pas recréé ;
  - garde-fou : refuse de tourner si la session Graph n'est pas sur le bon tenant.

Prérequis (PowerShell 7) :
  Connect-MgGraph -TenantId $Tenant -Scopes "User.ReadWrite.All","Organization.Read.All"

Usage :
  .\scripts\creer-recrues.ps1 -Tenant $Tenant -Domaine $Domaine
  .\scripts\creer-recrues.ps1 -Tenant $Tenant -Domaine $Domaine -WhatIf     # simulation
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)] [string] $Tenant,
    [Parameter(Mandatory)] [string] $Domaine,
    [string] $Fichier = "$PSScriptRoot\..\donnees\recrues-saison.csv",
    [string] $PaysUtilisation = "FR",
    [string] $FichierMotsDePasse = (Join-Path ([Environment]::GetFolderPath("MyDocuments")) "recrues-mots-de-passe.csv")
)
$ErrorActionPreference = "Stop"

function ConvertTo-Alias([string] $Prenom, [string] $Nom) {
    # « Manon Quéré » -> m.quere ; « Hugo Le Gall » -> h.legall
    $texte = ("{0}.{1}" -f $Prenom.Substring(0, 1), $Nom).ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD)
    $sansAccents = -join ($texte.ToCharArray() | Where-Object {
            [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne [Globalization.UnicodeCategory]::NonSpacingMark
        })
    $sansAccents -replace "[^a-z0-9.\-]", ""
}

function New-MotDePasseTemporaire {
    $lettres = "ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
    $corps = -join (1..10 | ForEach-Object { $lettres[(Get-Random -Maximum $lettres.Length)] })
    "B{0}-{1}!" -f $corps, (Get-Random -Minimum 10 -Maximum 99)
}

# Garde-fou : la session Graph est-elle sur le bon tenant, et le domaine y est-il vérifié ?
if (-not (Get-MgContext)) { throw "Pas de session Microsoft Graph : lancez d'abord Connect-MgGraph." }
$org = Get-MgOrganization | Select-Object -First 1
$domainesVerifies = @($org.VerifiedDomains.Name)
if ($domainesVerifies -notcontains $Tenant) {
    throw "La session Graph n'est pas sur le tenant $Tenant (domaines vus : $($domainesVerifies -join ', '))."
}
if ($domainesVerifies -notcontains $Domaine) {
    throw "Le domaine $Domaine n'est pas vérifié dans le tenant : terminez le TP 01, ou utilisez -Domaine $Tenant."
}

$recrues = Import-Csv -Path $Fichier -Encoding UTF8
$bilan = foreach ($r in $recrues) {
    $alias = ConvertTo-Alias $r.prenom $r.nom
    $upn = "$alias@$Domaine"

    $existant = Get-MgUser -Filter "userPrincipalName eq '$upn'" -Property Id, UsageLocation -ErrorAction SilentlyContinue
    if ($existant) {
        [pscustomobject]@{ UPN = $upn; Etat = "existe déjà"; MotDePasseTemporaire = "" }
        continue
    }

    $motDePasse = New-MotDePasseTemporaire
    if ($PSCmdlet.ShouldProcess($upn, "Créer le compte")) {
        $null = New-MgUser -DisplayName "$($r.prenom) $($r.nom)" `
            -GivenName $r.prenom -Surname $r.nom `
            -UserPrincipalName $upn -MailNickname $alias `
            -Department $r.service -JobTitle $r.fonction -OfficeLocation $r.cabinet `
            -CompanyName "Brumea" -UsageLocation $PaysUtilisation `
            -AccountEnabled `
            -PasswordProfile @{ Password = $motDePasse; ForceChangePasswordNextSignIn = $true }
        [pscustomobject]@{ UPN = $upn; Etat = "créé"; MotDePasseTemporaire = $motDePasse }
    }
}

$bilan | Format-Table UPN, Etat -AutoSize
$crees = @($bilan | Where-Object Etat -eq "créé")
if ($crees.Count) {
    $crees | Select-Object UPN, MotDePasseTemporaire | Export-Csv -Path $FichierMotsDePasse -NoTypeInformation -Encoding utf8
    Write-Host ("{0} compte(s) créé(s). Mots de passe temporaires : {1}" -f $crees.Count, $FichierMotsDePasse) -ForegroundColor Green
    Write-Host "Transmettez-les par un canal séparé (manager, courrier), puis supprimez ce fichier." -ForegroundColor Yellow
}
Write-Host "Licence : aucune attribution ici. Elle vient du groupe LIC-Entra-P2 (licence par groupe)." -ForegroundColor Cyan
