<#
verifier-avant-synchro.ps1 - contrôle les comptes AD avant de les synchroniser vers Entra ID
(l'essentiel de ce que fait l'outil IdFix de Microsoft). Ne modifie rien.

SQUELETTE DU TP 04 : copiez-le dans scripts\, puis remplacez chaque  throw "TODO : …"  par le code demandé.

Contrôles :
  - UPN absent, ou sur un suffixe non routable (brumea.local) ou non vérifié dans le tenant ;
  - UPN avec un caractère interdit (espace, accent…) ;
  - UPN en double ;
  - adresse de messagerie en double entre deux comptes (mail et proxyAddresses) : erreur AttributeValueMustBeUnique.

À lancer sur SRV01 (outils RSAT AD installés) ou DC01, dans PowerShell 7 ou Windows PowerShell 5.1.

Usage :
  .\scripts\verifier-avant-synchro.ps1 -Domaine $Domaine
  .\scripts\verifier-avant-synchro.ps1 -Domaine $Domaine -SearchBase "OU=Quimper,OU=Brumea,DC=brumea,DC=local"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string] $Domaine,                      # suffixe UPN vérifié dans le tenant
    [string] $SearchBase = "OU=Brumea,DC=brumea,DC=local",
    [string[]] $AutresSuffixesVerifies = @()                       # par exemple brumeaNN.onmicrosoft.com
)
$ErrorActionPreference = "Stop"
Import-Module ActiveDirectory

$verifies = @($Domaine) + $AutresSuffixesVerifies | ForEach-Object { $_.ToLowerInvariant() }
$comptes = @(Get-ADUser -Filter * -SearchBase $SearchBase -Properties UserPrincipalName, mail, proxyAddresses)
$problemes = New-Object System.Collections.Generic.List[object]
function Ajouter($controle, $compte, $valeur, $piste) {
    $problemes.Add([pscustomobject]@{ Controle = $controle; Compte = $compte; Valeur = $valeur; Piste = $piste })
}

# 1. UPN : présent, routable, vérifié, sans caractère interdit
foreach ($c in $comptes) {
    if (-not $c.UserPrincipalName) {
        Ajouter "UPN absent" $c.SamAccountName "" "Set-ADUser -UserPrincipalName"
        continue
    }
    # TODO : extraire le suffixe de l'UPN (ce qui suit le @, en minuscules) dans $suffixe ;
    #        s'il n'est pas dans $verifies, appeler :
    #        Ajouter "UPN non routable ou non vérifié" $c.SamAccountName $c.UserPrincipalName "ajouter le suffixe $Domaine à la forêt et changer l'UPN"
    throw "TODO : contrôler le suffixe de l'UPN"
    if ($c.UserPrincipalName -notmatch "^[A-Za-z0-9._'\-]+@[A-Za-z0-9.\-]+$") {
        Ajouter "UPN : caractère interdit" $c.SamAccountName $c.UserPrincipalName "retirer espaces et accents"
    }
}

# 2. UPN en double (Entra ID exige un UPN unique)
$comptes | Where-Object UserPrincipalName |
    Group-Object { $_.UserPrincipalName.ToLowerInvariant() } |
    Where-Object Count -gt 1 |
    ForEach-Object { Ajouter "UPN en double" (($_.Group.SamAccountName) -join ", ") $_.Name "un UPN par compte" }

# 3. Adresses en double entre comptes (mail et proxyAddresses smtp:/SMTP:)
$adresses = foreach ($c in $comptes) {
    foreach ($p in @($c.proxyAddresses)) {
        if ($p -match "^smtp:(.+)$") { [pscustomobject]@{ Adresse = $Matches[1].ToLowerInvariant(); Compte = $c.SamAccountName } }
    }
    if ($c.mail) { [pscustomobject]@{ Adresse = $c.mail.ToLowerInvariant(); Compte = $c.SamAccountName } }
}
# TODO : regrouper $adresses par Adresse (Group-Object), garder les adresses portées par AU MOINS DEUX comptes
#        différents (attention : le mail et l'adresse SMTP principale d'un même compte sont identiques),
#        et pour chacune appeler :
#        Ajouter "Adresse en double" "<comptes séparés par des virgules>" <adresse> "AttributeValueMustBeUnique : garder l'adresse sur un seul compte"
throw "TODO : détecter les adresses en double entre comptes"

# Bilan
Write-Host ("{0} compte(s) contrôlé(s) sous {1}" -f $comptes.Count, $SearchBase)
if ($problemes.Count) {
    $problemes | Sort-Object Controle, Compte | Format-Table Controle, Compte, Valeur, Piste -AutoSize -Wrap
    Write-Host ("ÉCHEC : {0} problème(s) à corriger avant la synchronisation." -f $problemes.Count) -ForegroundColor Red
    exit 1
}
Write-Host "OK : aucun problème détecté." -ForegroundColor Green
