# Correction du TP 13 – Atelier de synthèse : le cabinet de Saint-Malo

Fichier corrigé : `solutions/13-atelier-synthese/scripts/verifier-cabinet.ps1` (à copier dans `scripts/`). La check-list remplie est celle de `tp/13-atelier-synthese/check-list.md`, tous les points cochés.

## Déroulé attendu

| Étape | Durée | État à la fin |
|-------|-------|---------------|
| 1 | 3 min | check-list lue |
| 2 | 8 min | OU `SaintMalo`, 3 comptes AD |
| 3 | 7 min | 3 comptes synchronisés |
| 4 | 5 min | `DYN-Cabinet-SaintMalo` (3 membres), licences P2 héritées |
| 5 | 6 min | Authenticator de Tiphaine inscrit, `CA002` vérifiée par What If |
| 6 | 9 min | `UA-Cabinet-SaintMalo`, Tiphaine éligible Administrateur d'utilisateurs sur l'UA |
| 7 | 4 min | `DYN-Cabinet-SaintMalo` affecté au SAML Toolkit |
| 8 | 10 min | `verifier-cabinet.ps1` : 10 × `[OK]` |
| 9 | 3 min | bilan |

## Les commandes des étapes 4 à 7

```powershell
# Étape 4 – le groupe dynamique (TP 02)
$Groupe = New-MgGroup -DisplayName "DYN-Cabinet-SaintMalo" -Description "Salariés du cabinet de Saint-Malo (dynamique)" `
    -MailEnabled:$false -MailNickname "dyn-cabinet-saintmalo" -SecurityEnabled -GroupTypes "DynamicMembership" `
    -MembershipRule '(user.physicalDeliveryOfficeName -eq "Saint-Malo")' -MembershipRuleProcessingState "On"
Get-MgGroupMember -GroupId $Groupe.Id -All | ForEach-Object { $_.AdditionalProperties.displayName }   # après une à deux minutes

# Étape 5 – TAP du responsable (TP 09)
function Nouveau-Tap([string] $Upn) {
    $t = New-MgUserAuthenticationTemporaryAccessPassMethod -UserId $Upn -BodyParameter @{ lifetimeInMinutes = 60; isUsableOnce = $false }
    "$Upn  TAP : $($t.TemporaryAccessPass)"
}
Nouveau-Tap "t.lemoal@$Domaine"

# Étape 6 – l'unité administrative dynamique (TP 09) et l'éligibilité PIM à sa portée (TP 11)
$Ua = New-MgDirectoryAdministrativeUnit -BodyParameter @{
    displayName = "UA-Cabinet-SaintMalo"; description = "Salariés du cabinet de Saint-Malo"
    membershipType = "Dynamic"; membershipRule = '(user.physicalDeliveryOfficeName -eq "Saint-Malo")'
    membershipRuleProcessingState = "On" }
$Tiphaine = Get-MgUser -UserId "t.lemoal@$Domaine"
New-MgRoleManagementDirectoryRoleEligibilityScheduleRequest -BodyParameter @{
    action = "adminAssign"; justification = "Responsable du cabinet de Saint-Malo"
    principalId = $Tiphaine.Id
    roleDefinitionId = "fe930be7-5e62-47db-91af-98c3a49a38b1"          # Administrateur d'utilisateurs
    directoryScopeId = "/administrativeUnits/$($Ua.Id)"
    scheduleInfo = @{ startDateTime = (Get-Date).ToUniversalTime().ToString("o"); expiration = @{ type = "afterDuration"; duration = "P90D" } }
} | Select-Object Action, Status

# Étape 7 – affectation au SAML Toolkit (TP 10) : le rôle par défaut de l'application
$Sp = Get-MgServicePrincipal -Filter "displayName eq 'Microsoft Entra SAML Toolkit'"
$RoleApp = $Sp.AppRoles | Where-Object { $_.IsEnabled -and $_.AllowedMemberTypes -contains "User" } | Select-Object -First 1
$RoleId = if ($RoleApp) { $RoleApp.Id } else { [Guid]::Empty }
New-MgGroupAppRoleAssignment -GroupId $Groupe.Id -PrincipalId $Groupe.Id -ResourceId $Sp.Id -AppRoleId $RoleId |
    Select-Object PrincipalDisplayName, ResourceDisplayName
```

Dans le portail, l'étape 7 se fait par **Applications d'entreprise** > **Microsoft Entra SAML Toolkit** > **Utilisateurs et groupes** > **+ Ajouter un utilisateur/groupe** > `DYN-Cabinet-SaintMalo` > **Attribuer** : le portail choisit lui-même le rôle par défaut.

Sortie attendue de `verifier-cabinet.ps1` :

```text
=== Vérification du cabinet SaintMalo ===
[OK]      1. OU SaintMalo dans l'AD : OU=SaintMalo,OU=Cabinets,OU=Brumea,DC=brumea,DC=local
[OK]      2. Comptes AD (activés, UPN @brumea01.<domaine>, bureau Saint-Malo) : c.rolland, g.briand, t.lemoal
[OK]      3. Comptes synchronisés dans Entra ID : 3 compte(s) synchronisé(s)
[OK]      4. Licence Microsoft Entra ID P2 : P2 attribuée aux 3 compte(s)
[OK]      5. Groupe dynamique DYN-Cabinet-SaintMalo : 3 membre(s)
[OK]      6. Accès conditionnel : CA002 couvre les comptes : MFA exigée ; 2 compte(s) de secours exclu(s)
[OK]      7. MFA inscrite pour t.lemoal : microsoftAuthenticatorAuthenticationMethod
[OK]      8. Unité administrative UA-Cabinet-SaintMalo : 3 membre(s)
[OK]      9. t.lemoal éligible Administrateur d'utilisateurs sur UA-Cabinet-SaintMalo : éligible jusqu'au 26/02/2027
[OK]     10. DYN-Cabinet-SaintMalo affecté au SAML Toolkit : affecté

Bilan : les 10 points sont OK. Le cabinet SaintMalo peut ouvrir.
```

## Réponses

**Q1.** En général, oui. Au TP 04, l'OU `Cabinets` a été cochée en entier dans le filtrage : Entra Connect enregistre alors l'OU parente comme incluse, et toute nouvelle OU enfant l'est aussi (case cochée et grisée). Un nouveau cabinet ne serait pas synchronisé si l'on avait coché les OU `Rennes`, `Lorient` et `Vannes` une à une (le parent apparaît alors partiellement coché et les nouvelles enfants sont exclues), ou s'il était créé hors de `Cabinets`, comme `Quimper`, à la racine de `Brumea` (c'est Cloud Sync qui s'en charge, avec sa propre étendue). D'où l'intérêt de vérifier à chaque création d'OU.

**Q2.** Rien. La licence est venue de `LIC-Entra-P2` (groupe dynamique de tous les membres activés), Clémence est entrée dans `DYN-Paie` grâce à son service `Paie`, donc dans le périmètre de `CA005`, et Goulven dans `DYN-Tous-Comptables`. Un groupe **attribué** (`SG-Comptables`) aurait demandé une action manuelle, donc un oubli possible ; un groupe **dynamique** suit les attributs de l'AD. La qualité des attributs (service, fonction, bureau) devient donc une question de sécurité : un service mal saisi par les RH, c'est une licence ou une stratégie en moins.

**Q3.** Non : `CA002` cible **Tous les utilisateurs** (sauf les comptes de secours et le rôle de synchronisation). Tout nouveau compte est couvert dès sa création, sans rien toucher. Il aurait fallu intervenir si la stratégie avait ciblé une liste de groupes (par exemple un groupe par cabinet) : le nouveau cabinet aurait échappé à la MFA jusqu'à ce que quelqu'un y pense. C'est pour cela qu'on écrit les stratégies de base en « tous, sauf ».

**Q4.** **Éligible** : Tiphaine n'a aucun privilège tant qu'elle n'en a pas besoin ; si son compte est hameçonné, l'attaquant n'a rien, et chaque usage est justifié et tracé (TP 11). **Portée de l'UA** : elle ne peut agir que sur les trois salariés de Saint-Malo, pas sur Rennes ni sur les administrateurs (TP 09). Lundi, dans **Privileged Identity Management** > **Mes rôles** > **Rôles Microsoft Entra** > **Rôles éligibles** : **Administrateur d'utilisateurs**, étendue `UA-Cabinet-SaintMalo`, bouton **Activer** (2 heures maximum, MFA et justification, réglages du TP 11). Les comptes étant synchronisés, elle pourra par exemple révoquer leurs sessions, mais pas réinitialiser leur mot de passe sans écriture différée (TP 09, Q4).

**Q5.** Le code de sortie permet à une machine de savoir si tout va bien sans lire l'écran : une tâche planifiée peut envoyer un courriel quand le code n'est pas `0`, un pipeline (GitHub Actions, Azure DevOps) s'arrête en rouge, un script appelant teste `$LASTEXITCODE`. La vérification devient un contrôle automatique, relançable chaque jour pour détecter une dérive (quelqu'un a retiré un compte d'une exclusion, désactivé `CA002`, rendu Tiphaine active en permanence).

**6.** Goulven ouvre une session sur un poste joint au domaine (ou hybride, TP 05) avec son mot de passe AD ; le DC l'authentifie (Kerberos). Son mot de passe a été synchronisé par hachage (PHS, TP 04), il est le même dans le cloud. En ouvrant Outlook ou <https://myapps.microsoft.com>, Entra ID l'authentifie ; `CA002` exige la MFA ; n'ayant pas de méthode, il est invité à inscrire Authenticator (ou il utilise le TAP remis en main propre). `CA003` vérifie qu'il est en France, `CA004` qu'il n'utilise pas un protocole hérité. Il voit dans My Apps la vignette du SAML Toolkit (affectation de `DYN-Cabinet-SaintMalo`) ; un clic, Entra ID émet une assertion SAML signée, il est connecté sans nouvelle saisie. Tout cela laisse une trace dans le journal de connexion (TP 12).

**7.** Par exemple : « La MFA est exigée pour tous les utilisateurs et tous les accès, par l'accès conditionnel, avec deux comptes de secours exclus, testés et surveillés. Les connexions hors des pays autorisés, les protocoles hérités, et les connexions et comptes à risque (Entra ID Protection) sont bloqués ou soumis à une vérification renforcée. Plus aucun administrateur n'a de droits permanents, hors comptes de secours : les rôles sont éligibles dans PIM, activés pour 2 heures avec MFA, justification et, pour Administrateur général, approbation de la RSSI. Les délégations sont limitées par unité administrative. Les journaux de connexion et d'audit sont exportés et conservés, les suppressions sont restaurables, et les accès font l'objet de révisions périodiques. »

**8.** Au choix, parmi les évocations de la formation : Intune et la conformité des appareils (pour activer `CA005`) ; l'écriture différée des mots de passe (pour activer `CA007` et le libre-service sur les comptes synchronisés) ; Microsoft Sentinel ou au moins des règles d'alerte sur Log Analytics ; Entra ID Governance (packages d'accès, workflows d'arrivée et de départ) ; des clés FIDO2 pour les administrateurs et les comptes de secours ; la conversion du compte `admin` en éligible ; l'agent de protection par mot de passe sur les DC (mots de passe interdits aussi dans l'AD).

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| `New-ADOrganizationalUnit` : « already in use » | OU déjà créée (TP relancé) | continuer |
| `New-ADUser` : « The password does not meet the length, complexity, or history requirement » | stratégie de mot de passe du domaine modifiée | choisir un mot de passe plus long, le noter |
| Comptes absents d'Entra ID après la synchronisation | OU non incluse dans le filtrage, ou synchronisation pas encore passée | étape 3, assistant Entra Connect ; `Start-ADSyncSyncCycle -PolicyType Delta` |
| Test 2 : UPN en `@brumea.local` | `-UserPrincipalName` oublié ou `$Domaine` vide | `Set-ADUser -Server DC01 <sam> -UserPrincipalName "<sam>@$Domaine"`, puis synchronisation |
| Tests 4, 5, 8 en échec « calcul en cours » | groupes et UA dynamiques pas encore calculés | relancer le script deux minutes plus tard |
| `New-MgDirectoryAdministrativeUnit` : propriété `membershipType` inconnue | module Microsoft.Graph ancien | créer l'UA dans le portail (TP 09) ou utiliser `New-MgBetaDirectoryAdministrativeUnit` |
| Test 7 en échec alors qu'Authenticator est inscrit | inscription faite pour un autre compte | vérifier l'UPN dans Authenticator, refaire l'inscription |
| Test 9 : « attribution ACTIVE » | rôle attribué en actif au lieu d'éligible | retirer l'attribution active (PIM > **Attributions actives** > **Supprimer**) |
| Test 9 en échec juste après la demande | demande PIM en cours de traitement | relancer une minute plus tard |
| Test 10 : application introuvable | application renommée au TP 10 | adapter le nom dans le script |
| `Get-ADOrganizationalUnit` : « Unable to contact the server » | DC01 injoignable depuis SRV01 | `Test-NetConnection DC01 -Port 9389` (services web AD) |
