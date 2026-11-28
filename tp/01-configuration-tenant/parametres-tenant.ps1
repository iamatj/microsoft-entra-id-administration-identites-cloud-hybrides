<#
parametres-tenant.ps1 - contrôle (et corrige avec -Appliquer) les réglages du tenant Brumea
portés par la stratégie d'autorisation (authorizationPolicy) de Microsoft Graph.

SQUELETTE DU TP 01 : copiez-le dans scripts\, puis remplacez chaque  throw "TODO : …"  par le code demandé.

Prérequis (PowerShell 7, session Graph déjà ouverte) :
  Connect-MgGraph -TenantId $Tenant -Scopes "Policy.Read.All","Policy.ReadWrite.Authorization"

Usage :
  .\scripts\parametres-tenant.ps1               # contrôle seulement
  .\scripts\parametres-tenant.ps1 -Appliquer    # corrige ce qui n'est pas conforme, puis contrôle
#>
[CmdletBinding()]
param(
    [switch] $Appliquer
)
$ErrorActionPreference = "Stop"

if (-not (Get-MgContext)) {
    throw "Pas de session Microsoft Graph : lancez d'abord Connect-MgGraph (voir l'énoncé du TP 01)."
}

# Ce que Brumea veut (TP 01)
$attendu = [ordered]@{
    AllowedToCreateApps                       = $false                                   # inscription d'applications : Non
    AllowedToCreateTenants                    = $false                                   # création de tenants : Non
    AllowInvitesFrom                          = "adminsAndGuestInviters"                 # invitations : rôles d'administration et Inviteur d'invités
    GuestUserRoleId                           = "2af84b1e-32c8-42b7-82bc-daa82404023b"   # accès invité le plus restrictif
    AllowEmailVerifiedUsersToJoinOrganization = $false                                   # pas d'inscription libre par adresse e-mail vérifiée
    BlockMsolPowerShell                       = $true                                    # bloque l'ancien module MSOnline
}

function Lire-Parametres {
    # TODO : lire la stratégie d'autorisation du tenant dans $politique (une cmdlet Get-MgPolicy…)
    throw "TODO : remplir `$politique avec la stratégie d'autorisation"
    $droits = $politique.DefaultUserRolePermissions
    $creerTenants = $droits.AllowedToCreateTenants
    if ($null -eq $creerTenants) { $creerTenants = $droits.AdditionalProperties["allowedToCreateTenants"] }
    [ordered]@{
        AllowedToCreateApps                       = $droits.AllowedToCreateApps
        AllowedToCreateTenants                    = $creerTenants
        AllowInvitesFrom                          = $politique.AllowInvitesFrom
        GuestUserRoleId                           = "$($politique.GuestUserRoleId)"
        AllowEmailVerifiedUsersToJoinOrganization = $politique.AllowEmailVerifiedUsersToJoinOrganization
        BlockMsolPowerShell                       = $politique.BlockMsolPowerShell
        # gardés tels quels, pour ne pas les écraser au moment de la mise à jour
        _Droits                                   = $droits
    }
}

function Comparer($actuel) {
    foreach ($nom in $attendu.Keys) {
        [pscustomobject]@{
            Parametre = $nom
            Actuel    = $actuel[$nom]
            Attendu   = $attendu[$nom]
            # TODO : "OUI" si la valeur actuelle est égale à la valeur attendue, sinon "NON"
            #        (comparez les deux valeurs converties en texte : "$(…)")
            Conforme  = throw "TODO : calculer Conforme (OUI / NON)"
        }
    }
    $sd = (Get-MgPolicyIdentitySecurityDefaultEnforcementPolicy).IsEnabled
    [pscustomobject]@{
        Parametre = "SecuriteParDefaut (information)"
        Actuel    = $sd
        Attendu   = "True jusqu'au TP 07"
        Conforme  = "-"
    }
}

$actuel = Lire-Parametres
$resultat = @(Comparer $actuel)
$resultat | Format-Table -AutoSize
$ecarts = @($resultat | Where-Object Conforme -eq "NON")

if ($Appliquer -and $ecarts.Count) {
    $droits = $actuel._Droits
    # On renvoie toutes les permissions par défaut, pas seulement celles qu'on change :
    # un PATCH sur un type complexe peut remettre à zéro les sous-propriétés absentes.
    $permissions = @{
        AllowedToCreateApps                      = $attendu.AllowedToCreateApps
        AllowedToCreateTenants                   = $attendu.AllowedToCreateTenants
        AllowedToCreateSecurityGroups            = [bool]$droits.AllowedToCreateSecurityGroups
        AllowedToReadOtherUsers                  = [bool]$droits.AllowedToReadOtherUsers
        AllowedToReadBitlockerKeysForOwnedDevice = [bool]$droits.AllowedToReadBitlockerKeysForOwnedDevice
    }
    # TODO : appeler Update-MgPolicyAuthorizationPolicy avec les paramètres -AllowInvitesFrom, -GuestUserRoleId,
    #        -AllowEmailVerifiedUsersToJoinOrganization:<booléen>, -BlockMsolPowerShell:<booléen>
    #        et -DefaultUserRolePermissions $permissions, valeurs prises dans $attendu
    throw "TODO : appliquer les valeurs attendues avec Update-MgPolicyAuthorizationPolicy"
    Write-Host "Modification appliquée." -ForegroundColor Green
    $resultat = @(Comparer (Lire-Parametres))
    $resultat | Format-Table -AutoSize
    $ecarts = @($resultat | Where-Object Conforme -eq "NON")
}

Write-Host "À vérifier dans le portail (pas exposé par Graph) : « Restreindre l'accès au portail d'administration Microsoft Entra » = Oui." -ForegroundColor Yellow
if ($ecarts.Count) {
    Write-Host ("{0} réglage(s) non conforme(s). Relancez avec -Appliquer." -f $ecarts.Count) -ForegroundColor Red
} else {
    Write-Host "Tous les réglages contrôlés sont conformes." -ForegroundColor Green
}
