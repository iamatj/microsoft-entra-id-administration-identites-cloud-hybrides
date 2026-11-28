<#
applications-secrets-expirants.ps1 - liste les secrets et certificats d'applications qui expirent
dans les N prochains jours (ou qui ont déjà expiré) : inscriptions d'applications et principaux de service
(certificats de signature SAML des applications d'entreprise).

SQUELETTE DU TP 10 : complétez les deux TODO, puis copiez-le dans scripts\.

  .\scripts\applications-secrets-expirants.ps1                 # 30 jours
  .\scripts\applications-secrets-expirants.ps1 -Jours 1200 -Csv $HOME\secrets.csv

Prérequis : module Microsoft.Graph ; droit Application.Read.All (le script se connecte s'il ne l'est pas déjà).
Le script ne lit jamais la valeur d'un secret : Entra ID ne la rend pas, seules les dates sont lisibles.
#>
param(
    [int] $Jours = 30,
    [string] $Csv,
    [string] $Tenant
)
$ErrorActionPreference = "Stop"

if (-not (Get-MgContext)) {
    $connexion = @{ Scopes = "Application.Read.All"; NoWelcome = $true }
    if ($Tenant) { $connexion.TenantId = $Tenant }
    Connect-MgGraph @connexion
}

$maintenant = (Get-Date).ToUniversalTime()

# Une ligne du rapport pour un secret ou un certificat d'un objet (inscription ou principal de service)
function Nouvelle-Ligne($objet, [string] $typeObjet, [string] $type, $cle) {
    $fin = $cle.EndDateTime
    [pscustomobject]@{
        Application   = $objet.DisplayName
        AppId         = $objet.AppId
        Objet         = $typeObjet
        Type          = $type
        Nom           = if ($cle.DisplayName) { $cle.DisplayName } else { "$($cle.KeyId)" }
        Expiration    = $fin
        JoursRestants = [int] [math]::Floor(($fin - $maintenant).TotalDays)
    }
}

$proprietes = "Id", "AppId", "DisplayName", "PasswordCredentials", "KeyCredentials"
$lignes = @()

# 1. Inscriptions d'applications : secrets clients et certificats
foreach ($a in Get-MgApplication -All -Property $proprietes) {
    # TODO 1 : pour chaque élément $c de $a.PasswordCredentials, ajouter à $lignes
    #          Nouvelle-Ligne $a "Inscription" "Secret" $c ; idem pour $a.KeyCredentials avec le type "Certificat".
    throw "TODO 1 : une ligne par secret et par certificat de l'application $($a.DisplayName)"
}

# 2. Principaux de service : certificats de signature SAML (et secrets éventuels)
foreach ($s in Get-MgServicePrincipal -All -Property $proprietes) {
    # Un certificat SAML apparaît deux fois (usage Sign et Verify) : on garde Verify.
    foreach ($c in @($s.KeyCredentials | Where-Object Usage -eq "Verify")) {
        $lignes += Nouvelle-Ligne $s "Principal de service" "Certificat" $c
    }
    # Le certificat SAML s'accompagne d'un « secret » technique de même date de fin : on l'ignore.
    $finsCertificats = @($s.KeyCredentials.EndDateTime)
    foreach ($c in @($s.PasswordCredentials | Where-Object { $finsCertificats -notcontains $_.EndDateTime })) {
        $lignes += Nouvelle-Ligne $s "Principal de service" "Secret" $c
    }
}

# 3. Ce qui expire dans le délai (ou a déjà expiré)
# TODO 2 : $aTraiter = les lignes dont JoursRestants est inférieur ou égal à $Jours, triées par JoursRestants
#          (Where-Object, -le, Sort-Object ; entourez le tout de @( )).
throw "TODO 2 : garder les lignes qui expirent dans les $Jours jours"

Write-Host "`n=== Secrets et certificats : $($lignes.Count) au total, $($aTraiter.Count) expirent dans les $Jours jours ===" -ForegroundColor Cyan
if ($aTraiter.Count) {
    $aTraiter | Format-Table Application, Objet, Type, Nom, Expiration, JoursRestants -AutoSize
    $expires = @($aTraiter | Where-Object JoursRestants -lt 0).Count
    if ($expires) { Write-Host "$expires déjà expiré(s) : l'application correspondante ne peut plus s'authentifier." -ForegroundColor Red }
} else {
    Write-Host "Aucun secret ni certificat n'expire dans les $Jours jours." -ForegroundColor Green
}

if ($Csv) {
    $aTraiter | Export-Csv -Path $Csv -NoTypeInformation -Encoding utf8 -Delimiter ";"
    Write-Host "Export : $Csv" -ForegroundColor Green
}
