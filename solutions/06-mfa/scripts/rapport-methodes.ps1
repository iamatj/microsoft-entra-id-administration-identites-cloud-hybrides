<#
rapport-methodes.ps1 - état de l'inscription aux méthodes d'authentification (MFA, sans mot de passe, SSPR)
pour l'assureur : qui peut faire la MFA, qui ne peut pas, quels administrateurs sont exposés,
qui dépend encore du téléphone (SMS, appel). Ne modifie rien.

Source : le rapport « Détails de l'inscription des utilisateurs » d'Entra ID (licence P1 ou P2),
mis à jour avec quelques minutes à quelques heures de retard.

Prérequis (PowerShell 7) :
  Connect-MgGraph -TenantId $Tenant -Scopes "AuditLog.Read.All","UserAuthenticationMethod.Read.All"

Usage :
  .\scripts\rapport-methodes.ps1
  .\scripts\rapport-methodes.ps1 -InclureInvites
#>
[CmdletBinding()]
param(
    [switch] $InclureInvites,
    [string] $Sortie = (Join-Path ([Environment]::GetFolderPath("MyDocuments")) ("rapport-methodes-{0}.csv" -f (Get-Date -Format "yyyyMMdd")))
)
$ErrorActionPreference = "Stop"
if (-not (Get-MgContext)) { throw "Pas de session Microsoft Graph : lancez d'abord Connect-MgGraph." }

$telephone = @("mobilePhone", "alternateMobilePhone", "officePhone")
$details = Get-MgReportAuthenticationMethodUserRegistrationDetail -All
if (-not $InclureInvites) { $details = @($details | Where-Object { "$($_.UserType)" -eq "member" }) }

$lignes = foreach ($d in $details) {
    $methodes = @($d.MethodsRegistered)
    [pscustomobject]@{
        UPN            = $d.UserPrincipalName
        Admin          = [bool]$d.IsAdmin
        MfaInscrit     = [bool]$d.IsMfaRegistered
        MfaCapable     = [bool]$d.IsMfaCapable
        SansMotDePasse = [bool]$d.IsPasswordlessCapable
        SsprInscrit    = [bool]$d.IsSsprRegistered
        Telephone      = [bool]($methodes | Where-Object { $telephone -contains $_ })
        Methodes       = ($methodes -join ", ")
    }
}
$lignes = @($lignes | Sort-Object @{ e = "Admin"; Descending = $true }, MfaCapable, UPN)

$lignes | Format-Table UPN, Admin, MfaCapable, SansMotDePasse, SsprInscrit, Telephone, Methodes -AutoSize -Wrap
$lignes | Export-Csv -Path $Sortie -NoTypeInformation -Encoding utf8

# Synthèse
$total = $lignes.Count
$mfa = @($lignes | Where-Object MfaCapable).Count
$sansMdp = @($lignes | Where-Object SansMotDePasse).Count
$tel = @($lignes | Where-Object Telephone).Count
$adminsExposes = @($lignes | Where-Object { $_.Admin -and -not $_.MfaCapable })
$pct = if ($total) { [math]::Round(100 * $mfa / $total) } else { 0 }

Write-Host ""
Write-Host ("Comptes analysés              : {0}" -f $total)
Write-Host ("Capables de faire la MFA      : {0} ({1} %)" -f $mfa, $pct)
Write-Host ("Capables de se passer de mdp  : {0}" -f $sansMdp)
Write-Host ("Avec une méthode téléphone    : {0}" -f $tel)
if ($adminsExposes.Count) {
    Write-Host ("Administrateurs SANS MFA      : {0}" -f (($adminsExposes | ForEach-Object UPN) -join ", ")) -ForegroundColor Red
} else {
    Write-Host "Administrateurs SANS MFA      : aucun" -ForegroundColor Green
}
Write-Host ("Rapport enregistré            : {0}" -f $Sortie)
