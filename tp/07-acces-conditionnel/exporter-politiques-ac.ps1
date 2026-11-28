<#
exporter-politiques-ac.ps1 - exporte les stratégies d'accès conditionnel et les emplacements nommés en JSON,
un fichier par objet, clés triées : l'état de référence se versionne dans Git et se compare avec git diff.

SQUELETTE DU TP 07 : complétez les trois TODO, puis copiez-le dans scripts\.

  .\scripts\exporter-politiques-ac.ps1                       # vers C:\formation\ac
  .\scripts\exporter-politiques-ac.ps1 -Dossier D:\sauvegarde\ac

Prérequis : module Microsoft.Graph ; droit Policy.Read.All (le script se connecte s'il ne l'est pas déjà).
Le dossier est vidé de ses .json avant l'export : il reflète exactement le tenant.
#>
param(
    [string] $Dossier = (Join-Path $PSScriptRoot "..\ac"),
    [string] $Tenant
)
$ErrorActionPreference = "Stop"

if (-not (Get-MgContext)) {
    $connexion = @{ Scopes = "Policy.Read.All"; NoWelcome = $true }
    if ($Tenant) { $connexion.TenantId = $Tenant }
    Connect-MgGraph @connexion
}

# Trie les clés récursivement : deux exports du même état donnent deux fichiers identiques. (Fourni.)
function ConvertTo-Trie($objet) {
    if ($objet -is [System.Collections.IDictionary]) {
        $trie = [ordered]@{}
        foreach ($cle in ($objet.Keys | Sort-Object)) { $trie[$cle] = ConvertTo-Trie $objet[$cle] }
        return $trie
    }
    if ($objet -is [System.Collections.IEnumerable] -and $objet -isnot [string]) {
        return , @($objet | ForEach-Object { ConvertTo-Trie $_ })
    }
    return $objet
}

# Écrit un objet dans <Dossier>\<nom>.json (caractères interdits remplacés par _). (Fourni.)
function Ecrire-Json($objet, [string] $nom) {
    $fichier = Join-Path $Dossier (($nom -replace '[\\/:*?"<>|]', '_') + ".json")
    ConvertTo-Trie $objet | ConvertTo-Json -Depth 20 | Set-Content -Path $fichier -Encoding utf8
    $fichier
}

# Lit toutes les pages d'une collection Graph.
function Lire-Tout([string] $uri) {
    # TODO 1 : tant que $uri n'est pas vide :
    #   $page = Invoke-MgGraphRequest -Method GET -Uri $uri   (renvoie une table de hachage)
    #   ajouter $page.value à la liste des éléments, puis $uri = $page.'@odata.nextLink'
    # et renvoyer la liste.
    throw "TODO 1 : lire toutes les pages de $uri (Invoke-MgGraphRequest, @odata.nextLink)"
}

New-Item -ItemType Directory -Force -Path $Dossier | Out-Null
$Dossier = (Resolve-Path $Dossier).Path
Get-ChildItem -Path $Dossier -Filter *.json | Remove-Item

# Champs propres au tenant ou à l'instant : inutiles pour comparer, refusés à la réimportation.
$aRetirer = "id", "templateId", "createdDateTime", "modifiedDateTime", "deletedDateTime"

$politiques = @(Lire-Tout "v1.0/identity/conditionalAccess/policies")
foreach ($p in $politiques) {
    # TODO 2 : retirer de $p chaque champ de $aRetirer (une table de hachage a une méthode .Remove("cle")).
    throw "TODO 2 : retirer les champs $($aRetirer -join ', ') de la stratégie $($p.displayName)"

    # TODO 3 : écrire le fichier avec Ecrire-Json, nommé d'après $p.displayName (ajoutez $null = devant).
    throw "TODO 3 : écrire ac\$($p.displayName).json avec Ecrire-Json"
}

$emplacements = @(Lire-Tout "v1.0/identity/conditionalAccess/namedLocations")
foreach ($e in $emplacements) {
    foreach ($champ in $aRetirer) { $e.Remove($champ) }
    $null = Ecrire-Json $e ("emplacement-" + $e.displayName)
}

Write-Host "$($politiques.Count) stratégie(s) et $($emplacements.Count) emplacement(s) exportés dans $Dossier" -ForegroundColor Green
