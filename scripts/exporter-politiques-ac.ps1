<#
exporter-politiques-ac.ps1 - exporte les stratégies d'accès conditionnel et les emplacements nommés en JSON,
un fichier par objet, clés triées : l'état de référence se versionne dans Git et se compare avec git diff.

  .\scripts\exporter-politiques-ac.ps1                       # vers C:\formation\ac
  .\scripts\exporter-politiques-ac.ps1 -Dossier D:\sauvegarde\ac

Prérequis : module Microsoft.Graph ; droit Policy.Read.All (le script se connecte s'il ne l'est pas déjà).
Le dossier est vidé de ses .json avant l'export : il reflète exactement le tenant (une stratégie supprimée
apparaît comme un fichier supprimé dans git status).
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

# Trie les clés récursivement : deux exports du même état donnent deux fichiers identiques.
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

# Écrit un objet dans <Dossier>\<nom>.json (caractères interdits dans un nom de fichier remplacés par _).
function Ecrire-Json($objet, [string] $nom) {
    $fichier = Join-Path $Dossier (($nom -replace '[\\/:*?"<>|]', '_') + ".json")
    ConvertTo-Trie $objet | ConvertTo-Json -Depth 20 | Set-Content -Path $fichier -Encoding utf8
    $fichier
}

# Lit toutes les pages d'une collection Graph (@odata.nextLink).
function Lire-Tout([string] $uri) {
    $elements = @()
    while ($uri) {
        $page = Invoke-MgGraphRequest -Method GET -Uri $uri
        $elements += $page.value
        $uri = $page.'@odata.nextLink'
    }
    $elements
}

New-Item -ItemType Directory -Force -Path $Dossier | Out-Null
$Dossier = (Resolve-Path $Dossier).Path
Get-ChildItem -Path $Dossier -Filter *.json | Remove-Item

# Champs propres au tenant ou à l'instant : inutiles pour comparer, refusés à la réimportation.
$aRetirer = "id", "templateId", "createdDateTime", "modifiedDateTime", "deletedDateTime"

$politiques = @(Lire-Tout "v1.0/identity/conditionalAccess/policies")
foreach ($p in $politiques) {
    foreach ($champ in $aRetirer) { $p.Remove($champ) }
    $null = Ecrire-Json $p $p.displayName
}

$emplacements = @(Lire-Tout "v1.0/identity/conditionalAccess/namedLocations")
foreach ($e in $emplacements) {
    foreach ($champ in $aRetirer) { $e.Remove($champ) }
    $null = Ecrire-Json $e ("emplacement-" + $e.displayName)
}

Write-Host "$($politiques.Count) stratégie(s) et $($emplacements.Count) emplacement(s) exportés dans $Dossier" -ForegroundColor Green
