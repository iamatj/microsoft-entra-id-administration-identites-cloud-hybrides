<#
rapport-gpo.ps1 - rapport des GPO du domaine : état, liaisons, filtrage de sécurité, alertes.
Signale les deux pièges du TP 03 : une GPO filtrée sur un groupe vide, une GPO sans liaison.
Produit aussi le rapport HTML complet de toutes les GPO (Get-GPOReport). Ne modifie rien.

SQUELETTE DU TP 03 : copiez-le dans scripts\, puis remplacez chaque  throw "TODO : …"  par le code demandé.

À lancer sur DC01 (ou un serveur avec les outils RSAT GPMC et AD), dans Windows PowerShell 5.1 ou PowerShell 7.

Usage :
  .\scripts\rapport-gpo.ps1
  .\scripts\rapport-gpo.ps1 -Dossier C:\Brumea\rapports
#>
[CmdletBinding()]
param(
    [string] $Dossier = (Join-Path ([Environment]::GetFolderPath("MyDocuments")) "rapports-gpo")
)
$ErrorActionPreference = "Stop"
Import-Module GroupPolicy, ActiveDirectory

New-Item -ItemType Directory -Force -Path $Dossier | Out-Null
$domaine = (Get-ADDomain).DNSRoot

$lignes = foreach ($gpo in (Get-GPO -All -Domain $domaine | Sort-Object DisplayName)) {
    [xml] $xml = Get-GPOReport -Guid $gpo.Id -ReportType Xml -Domain $domaine

    # Liaisons : chemin de l'OU (ou du domaine), avec « appliquée » (Enforced) et « désactivée »
    $liens = @(foreach ($l in @($xml.GPO.LinksTo)) {
            if (-not $l) { continue }
            $texte = $l.SOMPath
            if ($l.NoOverride -eq "true") { $texte += " [appliquée]" }
            if ($l.Enabled -eq "false") { $texte += " [désactivée]" }
            $texte
        })

    # Filtrage de sécurité : qui a le droit « Appliquer la stratégie de groupe »
    # TODO : garder, parmi toutes les permissions de la GPO (Get-GPPermission -Guid … -All), celles dont
    #        la propriété Permission vaut "GpoApply"
    throw "TODO : remplir `$appliquer avec les permissions GpoApply de la GPO"
    $cibles = @($appliquer | ForEach-Object { $_.Trustee.Name })

    # Alertes
    $alertes = @()
    if (-not $liens.Count) { $alertes += "aucune liaison" }
    if (-not $cibles.Count) { $alertes += "personne n'a le droit Appliquer" }
    throw "TODO : compléter la boucle ci-dessous (groupe de filtrage vide), puis supprimer cette ligne"
    foreach ($a in $appliquer | Where-Object { $_.Trustee.SidType -eq "Group" }) {
        # TODO : dans un bloc try { } catch { } (un groupe intégré ou d'un autre domaine peut refuser
        #        Get-ADGroupMember : dans ce cas, on ne dit rien), lire les membres du groupe
        #        (Get-ADGroupMember -Identity $a.Trustee.Sid.Value) ; s'il n'y en a aucun, ajouter à $alertes :
        #        "filtrée sur le groupe vide $($a.Trustee.Name)"
    }
    if ($gpo.GpoStatus -eq "AllSettingsDisabled") { $alertes += "tous les paramètres désactivés" }

    [pscustomobject]@{
        GPO      = $gpo.DisplayName
        Etat     = $gpo.GpoStatus
        Liens    = ($liens -join "; ")
        Filtrage = ($cibles -join ", ")
        Modifiee = $gpo.ModificationTime.ToString("yyyy-MM-dd HH:mm")
        Alertes  = ($alertes -join "; ")
    }
}

$lignes | Format-Table GPO, Liens, Filtrage, Alertes -AutoSize -Wrap

$csv = Join-Path $Dossier ("rapport-gpo-{0}.csv" -f (Get-Date -Format "yyyyMMdd"))
$html = Join-Path $Dossier ("toutes-les-gpo-{0}.html" -f (Get-Date -Format "yyyyMMdd"))
$lignes | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8
Get-GPOReport -All -ReportType Html -Path $html -Domain $domaine

$aRevoir = @($lignes | Where-Object Alertes)
if ($aRevoir.Count) {
    Write-Host ("{0} GPO à revoir : {1}" -f $aRevoir.Count, (($aRevoir | ForEach-Object GPO) -join ", ")) -ForegroundColor Red
} else {
    Write-Host "Aucune alerte." -ForegroundColor Green
}
Write-Host "Rapport CSV  : $csv"
Write-Host "Rapport HTML : $html"
