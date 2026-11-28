# Correction du TP 00 – Tour du tenant, licences, premières commandes

Fichier corrigé : `solutions/00-tour-du-tenant/scripts/inventaire-tenant.ps1`, à copier à la racine dans `scripts/`. Pour comparer avec le vôtre : `git diff --no-index solutions\00-tour-du-tenant\scripts\inventaire-tenant.ps1 scripts\inventaire-tenant.ps1`. Pour repartir de la correction : `Copy-Item solutions\00-tour-du-tenant\scripts\inventaire-tenant.ps1 scripts\ -Force`.

## Déroulé attendu

| Heure | Étape | Point de contrôle |
|-------|-------|-------------------|
| 9h50 | 1. Outils | PowerShell 7.4, modules Graph 2.x, `az`, `git` |
| 9h55 | 2. Portail | licence P2 lue, 2 administrateurs généraux repérés, l'invité repéré |
| 10h07 | 3. Graph | `Get-MgContext` en `Delegated`, `AAD_PREMIUM_P2` affiché |
| 10h19 | 4. AD | 13 comptes en `@brumea.local`, les deux Julien Martin comparés |
| 10h27 | 5. Azure CLI | `az account show` donne le même ID de locataire |
| 10h35 | 6. Script | le rapport s'affiche et le fichier est écrit |
| 10h45 | fin | pause |

## Réponses

**Q1.** Un administrateur général peut tout faire dans le tenant : créer des comptes, se donner n'importe quel rôle, désactiver la MFA, lire les journaux, et même prendre le contrôle des abonnements Azure (élévation d'accès). Un compte de stagiaire, souvent moins protégé et moins surveillé, est une cible de choix pour l'hameçonnage : s'il tombe, tout tombe. Microsoft recommande **moins de 5** administrateurs généraux (au moins 2, dont des comptes de secours), et le moindre privilège pour les autres (TP 09), juste-à-temps avec PIM (TP 11).

**Q2.**
- **P1** par rapport à Free : accès conditionnel (TP 07), groupes dynamiques et licences par groupe (TP 02), SSPR avec écriture différée pour les comptes synchronisés, Connect Health (TP 04), proxy d'application (TP 10), rôles personnalisés et unités administratives avec rôles délégués (TP 09).
- **P2** par rapport à P1 : Entra ID Protection, détection des risques et politiques basées sur le risque (TP 08), Privileged Identity Management (TP 11), révisions d'accès (TP 11, démonstration).
- Free : annuaire, SSO, sécurité par défaut, MFA via la sécurité par défaut. Microsoft 365 E5 contient P2 ; Microsoft 365 E3 et Business Premium contiennent P1.

**Q3.** Les rôles d'annuaire ne font pas partie des utilisateurs ni des groupes : les lire demande `RoleManagement.Read.Directory` (ou `Directory.Read.All`). Sans ce scope, `Get-MgDirectoryRole` répond `Insufficient privileges to complete the operation` (`Authorization_RequestDenied`, code 403). Graph applique les deux contrôles : le scope accordé à l'application **et** les droits du compte connecté. Même administrateur général, on ne voit que ce que les scopes autorisent.

**Q4.**

| Active Directory | Entra ID |
|------------------|----------|
| `sAMAccountName` (`BRUMEA\j.martin`) | aucun ; on se connecte avec l'UPN (`userPrincipalName`) |
| OU | aucune OU ; le plus proche : les **unités administratives** (TP 09), qui servent à déléguer, pas à appliquer des stratégies |
| GPO | aucun équivalent dans Entra ID ; les stratégies d'appareils passent par **Intune** ; les conditions d'accès par l'**accès conditionnel** |
| Kerberos, LDAP | OpenID Connect, OAuth 2.0, SAML, via HTTPS ; l'annuaire se lit par **Microsoft Graph** |
| `ObjectGUID` | `Id` (objectId) ; pour un compte synchronisé, l'`ObjectGUID` (ou `ms-DS-ConsistencyGuid`) encodé en base64 devient l'`OnPremisesImmutableId` (ancre source, TP 04) |

**Q5.** Dans l'AD, `j.martin` a `mail` = `julien.martin@<domaine>` et `proxyAddresses` = `SMTP:julien.martin@<domaine>` (le domaine du lab, ou `brumeaNN.onmicrosoft.com` si le lab n'en a pas). Dans le cloud, `julien.martin` a `Mail` = `julien.martin@brumeaNN.onmicrosoft.com`. Au TP 04, la synchronisation cherchera à les rapprocher par cette adresse (correspondance souple) : si elles diffèrent, on obtiendra deux Julien Martin.

**Q6.** Un abonnement Azure fait confiance à **un seul** tenant, qui authentifie ceux qui le gèrent. Un tenant peut avoir zéro, un ou plusieurs abonnements. Un abonnement peut être transféré vers un autre tenant (les attributions RBAC sont alors perdues). `--allow-no-subscriptions` permet de se connecter à un tenant qui n'a aucun abonnement (ou aucun auquel on a accès), par exemple pour utiliser `az ad …` ou obtenir un jeton Graph.

**Q7.** Le script reste neutre : il ne choisit ni le compte, ni le tenant, ni la méthode (interactive, code d'appareil, certificat d'une application). Il marche aussi bien lancé à la main qu'appelé par une tâche planifiée qui se connecte avec une identité d'application. Et il ne demande jamais plus de droits que nécessaire. Scopes minimum : `Organization.Read.All` (organisation, licences), `Domain.Read.All`, `User.Read.All`, `Group.Read.All` (ou `GroupMember.Read.All`), `RoleManagement.Read.Directory`. Un seul `Directory.Read.All` couvrirait tout, mais c'est plus large.

**Q8.** Rien, techniquement : mêmes points de terminaison (`login.microsoftonline.com`), mêmes API, mêmes licences (renommées Microsoft Entra ID P1/P2), mêmes scripts Graph. Seuls les noms ont changé dans les portails et la documentation. Ce qui a vraiment changé à la même époque, c'est le retrait des modules PowerShell AzureAD et MSOnline : les vieux scripts doivent être réécrits avec Microsoft Graph PowerShell.

**Q9.** Exemple : « L'AD gère nos postes Windows, nos GPO, nos partages de fichiers et nos applications internes, qui parlent Kerberos et LDAP ; Entra ID ne sait pas faire ça. Entra ID gère les accès à Microsoft 365 et aux applications web, avec la MFA et l'accès conditionnel exigés par l'assureur. On va relier les deux : les comptes restent créés dans l'AD et sont synchronisés dans le cloud (TP 04), avec le même mot de passe. »

## Le script corrigé

Les trois blocs à compléter :

```powershell
$skus = Get-MgSubscribedSku -All
$utilisateurs = Get-MgUser -All -Property Id, DisplayName, UserPrincipalName, UserType, AccountEnabled, OnPremisesSyncEnabled
$invites = @($utilisateurs | Where-Object UserType -eq "Guest")
$synchro = @($utilisateurs | Where-Object OnPremisesSyncEnabled)
$desactives = @($utilisateurs | Where-Object { -not $_.AccountEnabled })
$roleAG = Get-MgDirectoryRole -Filter "roleTemplateId eq '62e90394-69f5-4237-9190-012177145e10'"
$admins = @(Get-MgDirectoryRoleMember -DirectoryRoleId $roleAG.Id -All | ForEach-Object { $_.AdditionalProperties.userPrincipalName })
```

Le fichier de la correction traite aussi le cas où un membre du rôle n'est pas un utilisateur (un principal de service ou un groupe) et ajoute `-PassThru` pour renvoyer un objet.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| `Connect-MgGraph` : rien ne s'ouvre, ou erreur WAM | pas de navigateur par défaut dans la session RDP | `Connect-MgGraph … -UseDeviceCode`, puis <https://microsoft.com/devicelogin> |
| `The term 'Connect-MgGraph' is not recognized` | session Windows PowerShell 5.1 au lieu de PowerShell 7, ou module absent | ouvrir « PowerShell 7 » ; sinon `Install-Module Microsoft.Graph -Scope CurrentUser` (5 à 10 min) |
| `Assembly with same name is already loaded` | deux versions des modules Graph mélangées dans la même session | fermer PowerShell, en rouvrir un, ne pas importer d'autre version à la main |
| `Insufficient privileges to complete the operation` | scope manquant | `Disconnect-MgGraph`, puis reconnexion avec la liste complète des scopes |
| `Get-MgUser` : `UserType` vide | `-Property` oublié | ajouter `-Property` |
| Le portail ne montre pas la colonne « Synchronisation locale activée » | colonne masquée | **Gérer l'affichage > Modifier les colonnes** |
| `az login` : `No subscriptions found` | aucun abonnement visible pour ce compte | `--allow-no-subscriptions` ; prévenir le formateur (l'abonnement sert au TP 02) |
| `az : The term 'az' is not recognized` | PATH pas rechargé après l'installation | fermer et rouvrir PowerShell 7 |
| `Get-ADUser` introuvable | module AD absent | `Install-WindowsFeature RSAT-AD-PowerShell` (dans une console administrateur) |
| Le script s'arrête sur `TODO : …` | un `throw` du squelette est resté | remplacer la ligne `throw` par le code demandé |

## Bonus

`Find-MgGraphCommand` renvoie, pour chaque cmdlet, les autorisations possibles (de la moins large à la plus large). `-Debug` montre la requête HTTP : `GET https://graph.microsoft.com/v1.0/users?$select=…`. Graph Explorer fait les mêmes appels en REST, avec son propre consentement.
