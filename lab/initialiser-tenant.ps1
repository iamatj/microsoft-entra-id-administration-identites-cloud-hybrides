<#
initialiser-tenant.ps1 - met le tenant brumeaNN.onmicrosoft.com dans l'état « monté vite fait par le prestataire ».
À lancer une fois par tenant, la veille, dans PowerShell 7 (pwsh), avec le compte admin@brumeaNN.onmicrosoft.com.
Relançable sans risque.

Ce qu'il fait (ce sont les défauts que les TP corrigent) :
  - sécurité par défaut désactivée ;
  - tous les utilisateurs peuvent inscrire des applications et inviter des invités ;
  - stagiaire.it, administrateur global permanent (TP 09 et TP 11) ;
  - julien.martin, compte cloud qui correspondra à j.martin de l'AD (TP 04) ;
  - un invité « consultant » (TP 01).

  .\initialiser-tenant.ps1 -NN 01
  .\initialiser-tenant.ps1 -NN 01 -NomTenant client-formation01.onmicrosoft.com   # si le client a choisi un autre nom
#>
param(
    [string] $NN = "01",
    [string] $MotDePasse = "Brumea-Lab-2026!",
    [string] $NomTenant = ""
)
$ErrorActionPreference = "Stop"
$Tenant = if ($NomTenant) { $NomTenant } else { "brumea$NN.onmicrosoft.com" }
$bilan = [ordered]@{}

Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "User.ReadWrite.All", "Directory.ReadWrite.All", `
    "RoleManagement.ReadWrite.Directory", "Policy.ReadWrite.Authorization", "Policy.ReadWrite.SecurityDefaults", "User.Invite.All"

# 1. Sécurité par défaut désactivée
Update-MgPolicyIdentitySecurityDefaultEnforcementPolicy -IsEnabled:$false
$bilan["Sécurité par défaut"] = "désactivée (TP 01, TP 07)"

# 2. Paramètres permissifs
Update-MgPolicyAuthorizationPolicy -AllowInvitesFrom "everyone" -DefaultUserRolePermissions @{ AllowedToCreateApps = $true; AllowedToCreateTenants = $true }
$bilan["Paramètres utilisateur"] = "permissifs (TP 01)"

# 3. Comptes cloud du prestataire
function Assurer-Compte($alias, $nom, $mail, $fonction) {
    $upn = "$alias@$Tenant"
    $u = Get-MgUser -Filter "userPrincipalName eq '$upn'" -ErrorAction SilentlyContinue
    if (-not $u) {
        $u = New-MgUser -DisplayName $nom -UserPrincipalName $upn -MailNickname $alias -JobTitle $fonction `
            -UsageLocation "FR" -AccountEnabled -PasswordProfile @{ Password = $MotDePasse; ForceChangePasswordNextSignIn = $false }
    }
    if ($mail) { Update-MgUser -UserId $u.Id -Mail $mail }
    $u
}
$stagiaire = Assurer-Compte "stagiaire.it" "Stagiaire Informatique" $null "Stagiaire informatique"
$null = Assurer-Compte "julien.martin" "Julien Martin" "julien.martin@$Tenant" "Chef de mission"
$bilan["Comptes cloud"] = "stagiaire.it, julien.martin"

# 4. stagiaire.it administrateur global permanent
$ga = "62e90394-69f5-4237-9190-012177145e10"   # Administrateur général (Global Administrator)
$deja = Get-MgRoleManagementDirectoryRoleAssignment -Filter "roleDefinitionId eq '$ga' and principalId eq '$($stagiaire.Id)'"
if (-not $deja) {
    New-MgRoleManagementDirectoryRoleAssignment -PrincipalId $stagiaire.Id -RoleDefinitionId $ga -DirectoryScopeId "/" | Out-Null
}
$bilan["stagiaire.it"] = "administrateur global permanent (TP 09)"

# 5. Un invité
if (-not (Get-MgUser -Filter "userType eq 'Guest'" -Top 1)) {
    New-MgInvitation -InvitedUserEmailAddress "consultant.brumea@example.com" -InvitedUserDisplayName "Consultant externe" `
        -InviteRedirectUrl "https://myapps.microsoft.com" -SendInvitationMessage:$false | Out-Null
}
$bilan["Invité"] = "consultant.brumea@example.com (TP 01)"

Write-Host "`n=== Tenant $Tenant ===" -ForegroundColor Cyan
foreach ($e in $bilan.GetEnumerator()) { Write-Host ("{0,-24} {1}" -f $e.Key, $e.Value) -ForegroundColor Green }
Write-Host "`nLicences présentes :"
Get-MgSubscribedSku | Select-Object SkuPartNumber, @{ n = "Utilisées"; e = { $_.ConsumedUnits } }, @{ n = "Total"; e = { $_.PrepaidUnits.Enabled } } | Format-Table
Write-Host "Il faut AAD_PREMIUM_P2 (ou un pack qui le contient, par ex. SPE_E5). Sinon : Facturation > Licences > essai Microsoft Entra ID P2." -ForegroundColor Yellow
