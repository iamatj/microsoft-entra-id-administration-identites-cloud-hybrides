# TP 00 – Tour du tenant, licences, premières commandes

| Durée | Branche | Correction |
|-------|---------|------------|
| 55 min (jour 1, 9h50 – 10h45) | `tp-00-tour-du-tenant` | `solutions/00-tour-du-tenant/` (`README.md` et `scripts/inventaire-tenant.ps1`) |

## L'incident

> Lundi, 9h. Inès Haddad pose sur la table le courrier de l'assureur cyber : « Avant le 31 décembre, un inventaire des identités : qui a un compte, qui est administrateur, quelles licences. » Yannick Morvan connaît son Active Directory par cœur. Le tenant Microsoft Entra ID, lui, a été monté par le prestataire : personne ne sait ce qu'il contient.

## Objectifs

- Se repérer dans le Centre d'administration Microsoft Entra : vue d'ensemble, utilisateurs, groupes, rôles, licences.
- Identifier l'édition du tenant (Free, P1, P2) et les licences disponibles.
- Se connecter à Microsoft Graph PowerShell avec les bonnes autorisations (scopes), et à Azure CLI.
- Comparer un compte Active Directory et un compte Entra ID.
- Écrire un premier script d'inventaire, réutilisé par l'assureur et par les TP suivants.

## Point de départ

Ouvrez une session Bureau à distance sur **SRV01** avec `BRUMEA\Administrateur` (mot de passe `Brumea-Lab-2026!`). Ouvrez **PowerShell 7** (menu Démarrer, « PowerShell 7 (x64) », pas « Windows PowerShell »), puis :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-00-tour-du-tenant
```

Définissez vos variables. **Gardez cette fenêtre ouverte pendant tout le TP** : si vous la fermez, recollez ce bloc.

```powershell
$NN      = "01"                           # votre numéro de participant, sur deux chiffres
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"   # remplacez <domaine-du-lab> : il servira à partir du TP 01
```

> **Règle du lab** : un seul terminal PowerShell à la fois. Le navigateur est Edge, sur SRV01 ou sur votre poste.

## Étape 1 – Vérifier les outils (5 min)

```powershell
$PSVersionTable.PSVersion
Get-Module -ListAvailable Microsoft.Graph.Authentication, Microsoft.Graph.Beta.Users | Select-Object Name, Version
az version --query '"azure-cli"' -o tsv
git --version
```

**Résultat attendu** : PowerShell `7.4.x` ; les deux modules avec un numéro de version (2.x) ; Azure CLI `2.x` ; `git version 2.x`.

> **Piège – les modules AzureAD et MSOnline sont retirés.** Beaucoup de scripts trouvés sur Internet commencent par `Connect-AzureAD` ou `Connect-MsolService`. Ces modules ne fonctionnent plus : Microsoft les a retirés en 2025. Tout se fait avec **Microsoft Graph PowerShell** (`Connect-MgGraph`, cmdlets `*-Mg*`). Si vous trouvez `Get-AzureADUser`, l'équivalent est `Get-MgUser`.

## Étape 2 – Le tour du tenant dans le portail (12 min)

Dans Edge, ouvrez <https://entra.microsoft.com> et connectez-vous avec `admin@brumeaNN.onmicrosoft.com` (NN = votre numéro).

1. **Identité > Vue d'ensemble**, onglet **Vue d'ensemble**. Relevez : le **Nom** du tenant, l'**ID de locataire** (un GUID), le **Domaine principal**, la **Licence** affichée.
2. **Identité > Utilisateurs > Tous les utilisateurs**. Relevez les comptes, leur **Type d'utilisateur** (Membre ou Invité) et la colonne **Synchronisation locale activée** (ajoutez-la avec **Gérer l'affichage > Modifier les colonnes** si elle n'apparaît pas).
3. **Identité > Groupes > Tous les groupes** : combien de groupes ?
4. **Identité > Rôles et administrateurs > Rôles et administrateurs**, puis cliquez sur **Administrateur général** (Global Administrator, souvent appelé « administrateur global »). Onglet **Attributions** : qui l'est ?
5. **Identité > Facturation > Licences > Tous les produits** : quels produits, combien de licences, combien attribuées ?
6. **Identité > Utilisateurs > Tous les utilisateurs**, cliquez sur **Consultant externe** : relevez son **Nom d'utilisateur principal** (UPN) et son type.

**Résultat attendu** : un tenant `brumeaNN`, une licence **Microsoft Entra ID P2** (essai), 4 comptes au moins : `admin`, `stagiaire.it`, `julien.martin` (membres) et `Consultant externe` (invité, UPN en `…#EXT#@brumeaNN.onmicrosoft.com`). Aucun compte synchronisé. Deux administrateurs généraux : `admin` et `stagiaire.it`.

**Q1** – Le stagiaire de l'informatique est administrateur général. Pourquoi est-ce un problème pour l'assureur ? Combien d'administrateurs généraux Microsoft recommande-t-il au maximum ?

**Q2** – Quelles fonctions apporte Entra ID P2 par rapport à P1, et P1 par rapport à Free ? Citez-en deux à chaque fois, et le TP de la formation qui en a besoin.

## Étape 3 – Première connexion à Microsoft Graph PowerShell (12 min)

```powershell
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "User.Read.All", "Group.Read.All", "Organization.Read.All", "Domain.Read.All", "RoleManagement.Read.Directory"
```

Une fenêtre de connexion s'ouvre : choisissez `admin@brumeaNN.onmicrosoft.com`. La première fois, Entra ID demande d'**accepter les autorisations** de l'application « Microsoft Graph Command Line Tools » : lisez la liste (ce sont les scopes demandés), puis acceptez.

**Résultat attendu** : pas de message (grâce à `-NoWelcome`), le prompt revient.

> **Si la fenêtre ne s'ouvre pas** (session Bureau à distance sans navigateur par défaut) : ajoutez `-UseDeviceCode` à la commande, ouvrez <https://microsoft.com/devicelogin> dans Edge et saisissez le code affiché.

```powershell
Get-MgContext | Select-Object Account, TenantId, AuthType, Scopes
```

**Résultat attendu** : `Account` = `admin@brumeaNN.onmicrosoft.com`, `AuthType` = `Delegated`, et vos 5 scopes (plus `openid`, `profile`, `email`, éventuellement `offline_access`).

```powershell
Get-MgOrganization | Select-Object DisplayName, Id, CountryLetterCode, @{ n = "Domaines"; e = { $_.VerifiedDomains.Name -join ", " } }
Get-MgSubscribedSku | Select-Object SkuPartNumber, CapabilityStatus, ConsumedUnits, @{ n = "Total"; e = { $_.PrepaidUnits.Enabled } }
```

**Résultat attendu** : `Id` = l'ID de locataire relevé dans le portail ; `Domaines` = `brumeaNN.onmicrosoft.com`. Une ligne `AAD_PREMIUM_P2` (c'est le nom technique d'Entra ID P2), `CapabilityStatus` = `Enabled`, `Total` = 100 pour un essai en général ; une ligne `SPE_E5` si l'organisme fournit Microsoft 365 E5.

```powershell
Get-MgUser -All -Property DisplayName, UserPrincipalName, UserType, AccountEnabled, OnPremisesSyncEnabled, CreatedDateTime |
    Select-Object DisplayName, UserPrincipalName, UserType, AccountEnabled, OnPremisesSyncEnabled, CreatedDateTime |
    Format-Table -AutoSize
```

**Résultat attendu** : les mêmes comptes qu'à l'étape 2. `OnPremisesSyncEnabled` est vide pour tous : aucun compte ne vient encore de l'AD (ce sera le TP 04).

> **Piège – `-Property`.** Sans `-Property`, `Get-MgUser` ne renvoie qu'une poignée d'attributs : `UserType` ou `OnPremisesSyncEnabled` seraient vides, sans erreur. Demandez toujours explicitement les attributs dont vous avez besoin.

```powershell
$ag = Get-MgDirectoryRole -Filter "roleTemplateId eq '62e90394-69f5-4237-9190-012177145e10'"
Get-MgDirectoryRoleMember -DirectoryRoleId $ag.Id | ForEach-Object { $_.AdditionalProperties.userPrincipalName }
```

**Résultat attendu** : `admin@…` et `stagiaire.it@…`. Le GUID `62e90394-…` est l'identifiant du modèle de rôle **Administrateur général**, identique dans tous les tenants : on filtre sur lui plutôt que sur le nom, qui dépend de la langue.

**Q3** – Pourquoi a-t-il fallu demander `RoleManagement.Read.Directory` ? Que se passe-t-il si on l'oublie ? (Essayez : `Disconnect-MgGraph`, reconnectez-vous sans ce scope, relancez les deux dernières commandes, puis reconnectez-vous avec la commande complète.)

## Étape 4 – Comparer avec l'Active Directory (8 min)

Les outils d'administration AD (RSAT) sont installés sur SRV01 : le module `ActiveDirectory` fonctionne directement dans PowerShell 7.

```powershell
Get-ADUser -Filter * -SearchBase "OU=Brumea,DC=brumea,DC=local" -Properties Department, Title, mail |
    Select-Object SamAccountName, UserPrincipalName, Department, Title, mail | Format-Table -AutoSize
Get-ADUser j.martin -Properties * | Select-Object SamAccountName, UserPrincipalName, DistinguishedName, ObjectGUID, objectSid, mail, proxyAddresses, Office, PasswordLastSet
Get-MgUser -UserId "julien.martin@$Tenant" -Property Id, UserPrincipalName, Mail, ProxyAddresses, JobTitle, UsageLocation, OnPremisesImmutableId |
    Select-Object Id, UserPrincipalName, Mail, ProxyAddresses, JobTitle, UsageLocation, OnPremisesImmutableId
```

**Résultat attendu** : 13 comptes AD (les 12 salariés et `svc-sauvegarde`), tous en `@brumea.local`. `j.martin` a un `DistinguishedName` (il vit dans une OU), un `ObjectGUID` et un SID. Le compte cloud `julien.martin` a un `Id` (GUID), pas d'OU, un `UsageLocation` = `FR`, et un `OnPremisesImmutableId` vide.

**Q4** – Remplissez le tableau : pour chaque notion AD, l'équivalent Entra ID (ou « aucun »).

| Active Directory | Entra ID |
|------------------|----------|
| `sAMAccountName` (`BRUMEA\j.martin`) | |
| OU (`OU=Rennes,OU=Cabinets…`) | |
| GPO | |
| Kerberos, LDAP | |
| `ObjectGUID` | |

**Q5** – Deux comptes pour Julien Martin : un dans l'AD, un dans le cloud créé par le prestataire. Notez leurs adresses de messagerie : on en reparlera au TP 04.

## Étape 5 – Azure CLI : le tenant et l'abonnement (8 min)

```powershell
az login --tenant $Tenant --allow-no-subscriptions
```

Edge s'ouvre : connectez-vous avec le même compte `admin`. S'il y a plusieurs abonnements, Azure CLI vous demande d'en choisir un : tapez le numéro de l'abonnement du lab.

**Résultat attendu** : la liste des abonnements accessibles, et une ligne `[Tenant and subscription selection]` ou `"isDefault": true` sur l'abonnement choisi.

```powershell
az account show --query "{abonnement:name, id:id, tenant:tenantId, compte:user.name}" -o table
az ad signed-in-user show --query "{nom:displayName, upn:userPrincipalName, id:id}" -o table
az ad user list --query "[].{nom:displayName, upn:userPrincipalName}" -o table
```

**Résultat attendu** : `tenant` = le même ID de locataire que dans Graph ; `compte` = `admin@…`. La liste des utilisateurs est la même que celle de `Get-MgUser` : `az ad` interroge, lui aussi, Microsoft Graph.

**Q6** – Un tenant et un abonnement Azure : quelle relation ? Un abonnement peut-il changer de tenant ? Un tenant peut-il avoir plusieurs abonnements, ou aucun ? À quoi sert `--allow-no-subscriptions` ?

## Étape 6 – Le script d'inventaire (10 min)

Copiez le squelette à sa place définitive, puis ouvrez-le :

```powershell
Copy-Item tp\00-tour-du-tenant\inventaire-tenant.ps1 scripts\
notepad scripts\inventaire-tenant.ps1
```

Remplacez chaque `throw "TODO : …"` par le code demandé (les commandes de l'étape 3 vous donnent presque tout). Enregistrez, puis :

```powershell
.\scripts\inventaire-tenant.ps1
```

**Résultat attendu** :

```
=== Inventaire du tenant brumeaNN (…ID…) ===
Domaines            : brumeaNN.onmicrosoft.com (principal)
Licences            : AAD_PREMIUM_P2 1/100 …
Utilisateurs        : 3 membres, 1 invité, 0 synchronisé(s), 0 désactivé(s)
Groupes             : 0
Administrateurs gén.: admin@brumeaNN.onmicrosoft.com, stagiaire.it@brumeaNN.onmicrosoft.com
Rapport enregistré  : C:\Users\Administrateur\Documents\inventaire-tenant-AAAAMMJJ.txt
```

Si un `TODO` reste, le script s'arrête sur `TODO : …` : c'est voulu, il ne fait jamais semblant de marcher.

**Q7** – Le script exige une session Graph ouverte et ne s'y connecte pas lui-même. Pourquoi est-ce un bon choix ? Quels scopes faut-il au minimum pour qu'il tourne ?

## Questions de fin

**Q8** – Microsoft a renommé Azure Active Directory en Microsoft Entra ID en 2023. Qu'est-ce qui a changé techniquement pour Brumea ?

**Q9** – Expliquez à Gwenaëlle, en trois phrases, pourquoi Entra ID ne remplace pas l'Active Directory de Brumea du jour au lendemain.

## Fin du TP

Ne supprimez rien : tout ce qui existe sert aux TP suivants. Vous pouvez garder la session Graph et la session Azure CLI ouvertes. Si vous voulez repartir proprement plus tard :

```powershell
Disconnect-MgGraph
```

## Bonus

- `Find-MgGraphCommand -Command Get-MgUser | Select-Object -First 1 -ExpandProperty Permissions` : quelles autorisations faut-il pour une cmdlet ?
- `Find-MgGraphPermission user.read -ExactMatch` puis `Find-MgGraphPermission group -PermissionType Delegated` : la liste des scopes.
- Ouvrez <https://developer.microsoft.com/graph/graph-explorer>, connectez-vous avec `admin`, et lancez `GET https://graph.microsoft.com/v1.0/subscribedSkus` : la même chose que `Get-MgSubscribedSku`, en REST.
- `Get-MgUser -All -Property DisplayName,UserPrincipalName -Debug` (puis `A` pour tout afficher) : voyez la requête HTTP réellement envoyée à Graph.
