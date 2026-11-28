<#
verifier-cabinet.ps1 - vérifie qu'un cabinet est prêt à ouvrir : AD, synchronisation, licence, groupe dynamique,
accès conditionnel, MFA du responsable, unité administrative, PIM, application. Affiche OK ou ÉCHEC pour chaque
point, et se termine par le code de sortie 1 s'il reste un échec (utilisable dans une tâche planifiée).

  .\scripts\verifier-cabinet.ps1 -Domaine $Domaine
  .\scripts\verifier-cabinet.ps1 -Cabinet Vannes -Bureau Vannes -Responsable s.daniel -Domaine $Domaine

Prérequis : à lancer sur SRV01 (module ActiveDirectory, DC01 joignable) ; module Microsoft.Graph ;
droits de lecture sur les utilisateurs, groupes, stratégies, méthodes d'authentification, rôles, unités
administratives et applications (le script se connecte s'il ne l'est pas déjà).
#>
param(
    [Parameter(Mandatory)] [string] $Domaine,       # suffixe UPN attendu : brumeaNN.<domaine-du-lab>
    [string] $Cabinet = "SaintMalo",                # nom de l'OU sous OU=Cabinets
    [string] $Bureau = "Saint-Malo",                # valeur de l'attribut Bureau (physicalDeliveryOfficeName)
    [string] $Responsable = "t.lemoal",             # sAMAccountName du responsable de cabinet
    [int] $NbComptes = 3,
    [string] $ServeurAD = "DC01",
    [string] $Tenant
)
$ErrorActionPreference = "Stop"
Import-Module ActiveDirectory

if (-not (Get-MgContext)) {
    $connexion = @{ NoWelcome = $true; Scopes = "User.Read.All", "Group.Read.All", "Directory.Read.All", "Policy.Read.All",
        "UserAuthenticationMethod.Read.All", "RoleManagement.Read.Directory", "AdministrativeUnit.Read.All", "Application.Read.All" }
    if ($Tenant) { $connexion.TenantId = $Tenant }
    Connect-MgGraph @connexion
}

$OuDn = "OU=$Cabinet,OU=Cabinets,OU=Brumea,DC=brumea,DC=local"
$NomGroupe = "DYN-Cabinet-$Cabinet"
$NomUa = "UA-Cabinet-$Cabinet"
$RoleUtilisateurs = "fe930be7-5e62-47db-91af-98c3a49a38b1"     # Administrateur d'utilisateurs

$resultats = [System.Collections.Generic.List[object]]::new()
$comptesAD = @(); $comptesCloud = @(); $groupe = $null; $ua = $null

# Lance un test : le bloc renvoie un détail s'il réussit, lève une erreur (throw) s'il échoue.
function Tester([int] $numero, [string] $libelle, [scriptblock] $test) {
    try { $detail = & $test; $ok = $true }
    catch { $detail = $_.Exception.Message; $ok = $false }
    $resultats.Add([pscustomobject]@{ Numero = $numero; Point = $libelle; Ok = $ok; Detail = "$detail" })
    if ($ok) { Write-Host ("[OK]     {0,2}. {1} : {2}" -f $numero, $libelle, $detail) -ForegroundColor Green }
    else     { Write-Host ("[ÉCHEC]  {0,2}. {1} : {2}" -f $numero, $libelle, $detail) -ForegroundColor Red }
}
function Exiger([bool] $condition, [string] $message) { if (-not $condition) { throw $message } }
function Get-ResponsableCloud {
    $r = $comptesCloud | Where-Object { $_.UserPrincipalName -like "$Responsable@*" } | Select-Object -First 1
    if (-not $r) { throw "$Responsable introuvable dans Entra ID (voir test 3)" }
    $r
}

Write-Host "`n=== Vérification du cabinet $Cabinet ===" -ForegroundColor Cyan

Tester 1 "OU $Cabinet dans l'AD" {
    $ou = Get-ADOrganizationalUnit -Server $ServeurAD -Identity $OuDn -Properties ProtectedFromAccidentalDeletion
    Exiger $ou.ProtectedFromAccidentalDeletion "OU non protégée contre la suppression accidentelle"
    $ou.DistinguishedName
}

Tester 2 "Comptes AD (activés, UPN @$Domaine, bureau $Bureau)" {
    $script:comptesAD = @(Get-ADUser -Server $ServeurAD -SearchBase $OuDn -Filter * -Properties Office)
    Exiger ($comptesAD.Count -ge $NbComptes) "$($comptesAD.Count) compte(s) dans l'OU, $NbComptes attendu(s)"
    $aCorriger = @($comptesAD | Where-Object { -not $_.Enabled -or $_.UserPrincipalName -notlike "*@$Domaine" -or $_.Office -ne $Bureau })
    Exiger ($aCorriger.Count -eq 0) "à corriger (désactivé, UPN ou bureau) : $($aCorriger.SamAccountName -join ', ')"
    $comptesAD.SamAccountName -join ", "
}

Tester 3 "Comptes synchronisés dans Entra ID" {
    Exiger ($comptesAD.Count -gt 0) "aucun compte AD (voir test 2)"
    $script:comptesCloud = @(foreach ($c in $comptesAD) {
        Get-MgUser -Filter "userPrincipalName eq '$($c.UserPrincipalName)'" `
            -Property Id, DisplayName, UserPrincipalName, OnPremisesSyncEnabled, AssignedLicenses
    })
    $absents = @($comptesAD | Where-Object { @($comptesCloud.UserPrincipalName) -notcontains $_.UserPrincipalName })
    Exiger ($absents.Count -eq 0) "absents d'Entra ID (filtrage par OU ? synchronisation ?) : $($absents.SamAccountName -join ', ')"
    $nonSync = @($comptesCloud | Where-Object { -not $_.OnPremisesSyncEnabled })
    Exiger ($nonSync.Count -eq 0) "comptes cloud, pas synchronisés : $($nonSync.UserPrincipalName -join ', ')"
    "$($comptesCloud.Count) compte(s) synchronisé(s)"
}

Tester 4 "Licence Microsoft Entra ID P2" {
    Exiger ($comptesCloud.Count -gt 0) "aucun compte dans Entra ID (voir test 3)"
    $skusP2 = @(Get-MgSubscribedSku | Where-Object { $_.ServicePlans.ServicePlanName -contains "AAD_PREMIUM_P2" } | ForEach-Object SkuId)
    Exiger ($skusP2.Count -gt 0) "aucune licence contenant AAD_PREMIUM_P2 dans le tenant"
    $sansP2 = @($comptesCloud | Where-Object { -not (@($_.AssignedLicenses.SkuId) | Where-Object { $skusP2 -contains $_ }) })
    Exiger ($sansP2.Count -eq 0) "sans P2 (LIC-Entra-P2 calculé ?) : $($sansP2.UserPrincipalName -join ', ')"
    "P2 attribuée aux $($comptesCloud.Count) compte(s)"
}

Tester 5 "Groupe dynamique $NomGroupe" {
    $script:groupe = Get-MgGroup -Filter "displayName eq '$NomGroupe'" -Property Id, DisplayName, GroupTypes, MembershipRule |
        Select-Object -First 1
    Exiger ([bool] $groupe) "groupe introuvable"
    Exiger ($groupe.GroupTypes -contains "DynamicMembership") "le groupe n'est pas dynamique"
    Exiger ($groupe.MembershipRule -match [regex]::Escape($Bureau)) "règle sans « $Bureau » : $($groupe.MembershipRule)"
    $membres = @(Get-MgGroupMember -GroupId $groupe.Id -All)
    $manquants = @($comptesCloud | Where-Object { @($membres.Id) -notcontains $_.Id })
    Exiger ($manquants.Count -eq 0) "pas encore membres (calcul en cours ?) : $($manquants.UserPrincipalName -join ', ')"
    "$($membres.Count) membre(s)"
}

Tester 6 "Accès conditionnel : CA002 couvre les comptes" {
    $ca = Get-MgIdentityConditionalAccessPolicy -All | Where-Object DisplayName -like "CA002-*" | Select-Object -First 1
    Exiger ([bool] $ca) "stratégie CA002-… introuvable"
    Exiger ($ca.State -eq "enabled") "CA002 est en état $($ca.State), attendu : enabled"
    $u = $ca.Conditions.Users
    Exiger ($u.IncludeUsers -contains "All") "CA002 ne cible pas Tous les utilisateurs"
    $exclus = @($comptesCloud | Where-Object { $u.ExcludeUsers -contains $_.Id })
    Exiger ($exclus.Count -eq 0) "exclus de CA002 : $($exclus.UserPrincipalName -join ', ')"
    $secours = @(Get-MgUser -Filter "startswith(userPrincipalName,'secours')")
    $secoursNonExclus = @($secours | Where-Object { $u.ExcludeUsers -notcontains $_.Id })
    Exiger ($secoursNonExclus.Count -eq 0) "comptes de secours NON exclus : $($secoursNonExclus.UserPrincipalName -join ', ')"
    "MFA exigée ; $($secours.Count) compte(s) de secours exclu(s)"
}

Tester 7 "MFA inscrite pour $Responsable" {
    $resp = Get-ResponsableCloud
    $methodes = @(Get-MgUserAuthenticationMethod -UserId $resp.Id |
        ForEach-Object { "$($_.AdditionalProperties.'@odata.type')" -replace "#microsoft.graph.", "" })
    $fortes = @($methodes | Where-Object { $_ -notin "passwordAuthenticationMethod", "temporaryAccessPassAuthenticationMethod" })
    Exiger ($fortes.Count -gt 0) "aucune méthode de MFA (méthodes présentes : $($methodes -join ', '))"
    $fortes -join ", "
}

Tester 8 "Unité administrative $NomUa" {
    $script:ua = Get-MgDirectoryAdministrativeUnit -Filter "displayName eq '$NomUa'" | Select-Object -First 1
    Exiger ([bool] $ua) "unité administrative introuvable"
    $membres = @(Get-MgDirectoryAdministrativeUnitMember -AdministrativeUnitId $ua.Id -All)
    $manquants = @($comptesCloud | Where-Object { @($membres.Id) -notcontains $_.Id })
    Exiger ($manquants.Count -eq 0) "pas membres de l'UA (calcul en cours ?) : $($manquants.UserPrincipalName -join ', ')"
    "$($membres.Count) membre(s)"
}

Tester 9 "$Responsable éligible Administrateur d'utilisateurs sur $NomUa" {
    $resp = Get-ResponsableCloud
    Exiger ([bool] $ua) "unité administrative introuvable (voir test 8)"
    $portee = "/administrativeUnits/$($ua.Id)"
    $eligible = @(Get-MgRoleManagementDirectoryRoleEligibilitySchedule -All -Filter "principalId eq '$($resp.Id)'" |
        Where-Object { $_.RoleDefinitionId -eq $RoleUtilisateurs -and $_.DirectoryScopeId -eq $portee })
    Exiger ($eligible.Count -gt 0) "aucune attribution éligible Administrateur d'utilisateurs sur l'UA"
    $actives = @(Get-MgRoleManagementDirectoryRoleAssignmentScheduleInstance -All -Filter "principalId eq '$($resp.Id)'" |
        Where-Object AssignmentType -eq "Assigned")
    Exiger ($actives.Count -eq 0) "le responsable a aussi une attribution ACTIVE (hors activation PIM) : à retirer"
    $fin = $eligible[0].ScheduleInfo.Expiration.EndDateTime
    if ($fin) { "éligible jusqu'au $($fin.ToString('dd/MM/yyyy'))" } else { "éligible, sans date de fin" }
}

Tester 10 "$NomGroupe affecté au SAML Toolkit" {
    Exiger ([bool] $groupe) "groupe $NomGroupe introuvable (voir test 5)"
    $sp = Get-MgServicePrincipal -Filter "displayName eq 'Microsoft Entra SAML Toolkit'" | Select-Object -First 1
    Exiger ([bool] $sp) "application d'entreprise Microsoft Entra SAML Toolkit introuvable"
    $affectations = @(Get-MgServicePrincipalAppRoleAssignedTo -ServicePrincipalId $sp.Id -All | Where-Object PrincipalId -eq $groupe.Id)
    Exiger ($affectations.Count -gt 0) "groupe non affecté à l'application"
    "affecté"
}

$echecs = @($resultats | Where-Object { -not $_.Ok })
Write-Host ""
if ($echecs.Count) {
    Write-Host "Bilan : $($resultats.Count - $echecs.Count) OK, $($echecs.Count) ÉCHEC (points $($echecs.Numero -join ', '))" -ForegroundColor Red
    exit 1
}
Write-Host "Bilan : les $($resultats.Count) points sont OK. Le cabinet $Cabinet peut ouvrir." -ForegroundColor Green
exit 0
