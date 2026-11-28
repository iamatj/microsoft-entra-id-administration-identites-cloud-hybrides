# TP 02 – Utilisateurs, groupes, licences et SSPR

| Durée | Branche | Correction |
|-------|---------|------------|
| 140 min (jour 1 : 65 min de 14h10 à 15h15, pause, puis 75 min de 15h30 à 16h45) | `tp-02-utilisateurs-groupes` | `solutions/02-utilisateurs-groupes/` (`README.md`, `scripts/creer-recrues.ps1`, `scripts/creer-groupes.ps1`) |

## L'incident

> Lundi, 14h. Douze recrues arrivent lundi prochain pour la saison fiscale. L'an dernier, le script du prestataire a « planté au milieu », trois recrues ont attendu leur licence une semaine, et le support a reçu quarante appels par semaine pour des mots de passe oubliés. Gwenaëlle Le Bihan : « Cette année, je veux que les comptes soient prêts vendredi soir, et que les gens se débrouillent seuls avec leur mot de passe. »

## Objectifs

- Comprendre et corriger un script de création de comptes : domaine de l'UPN, pays d'utilisation, licence.
- Créer des groupes de sécurité et Microsoft 365, attribués et dynamiques.
- Attribuer une licence par groupe plutôt qu'à la main.
- Distinguer un compte de service d'une identité managée.
- Activer la réinitialisation du mot de passe en libre-service (SSPR) pour un groupe pilote.

## Point de départ

Sur **SRV01**, dans **PowerShell 7** :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-02-utilisateurs-groupes
```

```powershell
$NN      = "01"                           # votre numéro de participant
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"   # le domaine vérifié au TP 01 (ou $Tenant si le lab n'en a pas)
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "User.ReadWrite.All", "Group.ReadWrite.All", "Organization.Read.All", "Application.Read.All"
Get-MgDomain | Select-Object Id, IsVerified, IsDefault
```

**Résultat attendu** : `$Domaine` apparaît avec `IsVerified` = `True`. Sinon, terminez l'étape 7 du TP 01, ou faites `$Domaine = $Tenant`.

`scripts/` contient le script du prestataire (`creer-recrues.ps1`, bogué) et vos scripts des TP précédents. `donnees/recrues-saison.csv` contient les 12 recrues.

## Étape 1 – Constater les bugs (10 min)

```powershell
Import-Csv donnees\recrues-saison.csv | Format-Table -AutoSize
notepad scripts\creer-recrues.ps1
```

Lisez le script sans le modifier. Puis lancez-le **tel quel** :

```powershell
.\scripts\creer-recrues.ps1 -Tenant $Tenant
```

**Résultat attendu** : une série d'erreurs rouges. Pour chaque recrue, `New-MgUser` échoue (`Property userPrincipalName is invalid` ou `The domain portion of the userPrincipalName property is invalid`), puis `Set-MgUserLicense` échoue à son tour (`Cannot bind argument to parameter 'UserId' because it is null`). Aucun compte n'est créé.

Le domaine n'est pas le seul problème. Créez un compte d'essai, sur le bon domaine cette fois, et donnez-lui une licence à la main, comme le fait le script :

```powershell
$sku = Get-MgSubscribedSku | Where-Object SkuPartNumber -eq "AAD_PREMIUM_P2"
$essai = New-MgUser -DisplayName "Test Licence" -UserPrincipalName "test.licence@$Domaine" -MailNickname "test.licence" `
    -AccountEnabled -PasswordProfile @{ Password = "Brumea-Essai-$(Get-Random)!"; ForceChangePasswordNextSignIn = $true }
Set-MgUserLicense -UserId $essai.Id -AddLicenses @(@{ SkuId = $sku.SkuId }) -RemoveLicenses @()
```

**Résultat attendu** : le compte est créé, mais `Set-MgUserLicense` échoue : `License assignment cannot be done for user with invalid usage location.`

```powershell
Update-MgUser -UserId $essai.Id -UsageLocation "FR"
Set-MgUserLicense -UserId $essai.Id -AddLicenses @(@{ SkuId = $sku.SkuId }) -RemoveLicenses @() | Select-Object DisplayName
Remove-MgUser -UserId $essai.Id
```

**Résultat attendu** : `Test Licence` (la licence passe), puis le compte est supprimé sans message (il part dans les utilisateurs supprimés pour 30 jours).

**Q1** – Listez tous les défauts du script du prestataire. Il y en a au moins six (pensez aussi aux accents des noms, au mot de passe et à ce qui se passe si on relance le script).

## Étape 2 – Corriger le script (22 min)

Corrigez `scripts/creer-recrues.ps1` directement (c'est le script de Brumea, pas un squelette). Ce qu'on attend :

| Défaut | Correction attendue |
|--------|---------------------|
| UPN en `@brumea.local` | nouveau paramètre obligatoire `-Domaine`, UPN = `<alias>@$Domaine` |
| alias avec accents et espaces (`m.quéré`, `h.le gall`) | supprimer accents et espaces : `m.quere`, `h.legall` (indice : `.Normalize([Text.NormalizationForm]::FormD)` puis retirer les caractères de catégorie `NonSpacingMark`) |
| pas de pays d'utilisation | `-UsageLocation "FR"` (paramètre `-PaysUtilisation`, `FR` par défaut) |
| licence à la main, sur « la première licence venue » | supprimer `Get-MgSubscribedSku` et `Set-MgUserLicense` : la licence viendra du groupe `LIC-Entra-P2` (étape 6) |
| mot de passe identique pour tous, jamais changé | mot de passe temporaire aléatoire, `ForceChangePasswordNextSignIn = $true`, enregistré dans un CSV de vos Documents (hors du dépôt) |
| erreur si le compte existe déjà | chercher d'abord le compte (`Get-MgUser -Filter "userPrincipalName eq '…'"`), et ne créer que s'il n'existe pas |
| aucun contrôle du tenant | vérifier que `$Tenant` et `$Domaine` font partie des domaines vérifiés (`(Get-MgOrganization).VerifiedDomains.Name`) |

Ajoutez aussi `-CompanyName "Brumea"`. Testez d'abord en simulation : ajoutez `[CmdletBinding(SupportsShouldProcess)]` avant `param(` et entourez `New-MgUser` d'un `if ($PSCmdlet.ShouldProcess($upn, "Créer le compte")) { … }`.

```powershell
.\scripts\creer-recrues.ps1 -Tenant $Tenant -Domaine $Domaine -WhatIf
```

**Résultat attendu** : 12 lignes `What if: Performing the operation "Créer le compte" on target "l.corre@brumeaNN.<domaine-du-lab>"` (et `m.quere@…`, `h.legall@…`, `c.nedelec@…`, sans accent ni espace). Rien n'est créé.

```powershell
.\scripts\creer-recrues.ps1 -Tenant $Tenant -Domaine $Domaine
.\scripts\creer-recrues.ps1 -Tenant $Tenant -Domaine $Domaine
```

**Résultat attendu** : au premier passage, 12 comptes `créé` et le chemin du CSV des mots de passe temporaires ; au second, 12 comptes `existe déjà`, aucune erreur.

```powershell
Get-MgUser -Filter "companyName eq 'Brumea'" -ConsistencyLevel eventual -CountVariable nb -Property DisplayName, UserPrincipalName, UsageLocation, Department, JobTitle, OfficeLocation |
    Format-Table DisplayName, UserPrincipalName, UsageLocation, Department, JobTitle, OfficeLocation -AutoSize
$nb
```

**Résultat attendu** : 12 recrues, `UsageLocation` = `FR`, service, fonction et cabinet renseignés.

> **Piège – `-ConsistencyLevel eventual`.** Filtrer sur `companyName` est une requête « avancée » de Graph : sans `-ConsistencyLevel eventual` et `-CountVariable`, elle est refusée (`Unsupported or invalid query filter clause`).

Si vous êtes bloqué, la correction est dans `solutions\02-utilisateurs-groupes\scripts\creer-recrues.ps1`.

## Étape 3 – Deux groupes attribués dans le portail (13 min)

<https://entra.microsoft.com>, **Identité > Groupes > Tous les groupes > Nouveau groupe**.

**SG-Comptables** :

| Champ | Valeur |
|-------|--------|
| Type de groupe | Sécurité |
| Nom du groupe | `SG-Comptables` |
| Description | `Comptables et assistants comptables (attribué)` |
| Les rôles Microsoft Entra peuvent être attribués au groupe | Non |
| Type d'appartenance | Attribué |
| Membres | les 8 recrues du service **Comptabilite** : Léa Corre, Hugo Le Gall, Yanis Bellec, Manon Quéré, Inès Le Roux, Lucas Prigent, Mathis Kerhervé, Zoé Le Corre |

**Créer**.

**Equipe-Lorient** :

| Champ | Valeur |
|-------|--------|
| Type de groupe | Microsoft 365 |
| Nom du groupe | `Equipe-Lorient` |
| Adresse e-mail du groupe | `equipe-lorient` |
| Description | `Équipe du cabinet de Lorient` |
| Type d'appartenance | Attribué |
| Propriétaires | `admin` |
| Membres | Yanis Bellec, Manon Quéré, Tom Hamon |

**Créer**.

```powershell
Get-MgGroup -Filter "displayName eq 'SG-Comptables' or displayName eq 'Equipe-Lorient'" -Property DisplayName, GroupTypes, SecurityEnabled, MailEnabled, Mail |
    Format-Table DisplayName, GroupTypes, SecurityEnabled, MailEnabled, Mail
```

**Résultat attendu** : `SG-Comptables` : `GroupTypes` vide, `SecurityEnabled` = `True`, `MailEnabled` = `False`. `Equipe-Lorient` : `GroupTypes` = `Unified`, `MailEnabled` = `True`, une adresse `equipe-lorient@…`.

**Q2** – Quelles différences entre un groupe de sécurité et un groupe Microsoft 365 ? Lequel utiliser pour donner accès à une application ? Pour une équipe Teams ?

## Étape 4 – Deux groupes dynamiques (20 min)

**DYN-Paie, dans le portail.** **Nouveau groupe** :

| Champ | Valeur |
|-------|--------|
| Type de groupe | Sécurité |
| Nom du groupe | `DYN-Paie` |
| Type d'appartenance | **Utilisateur dynamique** |

Cliquez sur **Ajouter une requête dynamique**. Dans le générateur de règles : **Propriété** `department`, **Opérateur** `Equals`, **Valeur** `Paie`. Ouvrez l'onglet **Modifier** (ou **Syntaxe de la règle**) : la règle s'écrit `user.department -eq "Paie"`.

Onglet **Valider les règles** : **Ajouter des utilisateurs**, choisissez Camille Perrot et Léa Corre, puis **Valider**. **Résultat attendu** : Camille Perrot ✓, Léa Corre ✗. **Enregistrer**, puis **Créer**.

**DYN-Tous-Comptables, en PowerShell :**

```powershell
New-MgGroup -DisplayName "DYN-Tous-Comptables" -Description "Tous les postes comptables (dynamique)" -MailNickname "dyn-tous-comptables" `
    -SecurityEnabled -MailEnabled:$false -GroupTypes "DynamicMembership" `
    -MembershipRule 'user.jobTitle -contains "omptable"' -MembershipRuleProcessingState "On" |
    Select-Object DisplayName, GroupTypes, MembershipRule
```

**Résultat attendu** : `GroupTypes` = `DynamicMembership`, la règle affichée.

> **Piège – le délai des groupes dynamiques.** Les membres ne sont pas calculés immédiatement : comptez de quelques minutes à plus d'une heure sur un tenant chargé. Dans le portail, ouvrez le groupe : **État du traitement de l'appartenance** passe de **Évaluation en cours** (ou **Non démarré**) à **Mise à jour terminée**. Ne recréez pas le groupe en croyant qu'il ne marche pas.

Pendant que le calcul tourne, regardez les deux groupes : **Groupes > DYN-Paie > Membres** (le bouton **Ajouter des membres** est grisé : on ne peut pas ajouter quelqu'un à la main dans un groupe dynamique).

```powershell
foreach ($g in "DYN-Paie", "DYN-Tous-Comptables") {
    $id = (Get-MgGroup -Filter "displayName eq '$g'").Id
    "{0} : {1}" -f $g, ((Get-MgGroupMember -GroupId $id -All).AdditionalProperties.displayName -join ", ")
}
```

**Résultat attendu**, une fois le calcul fini : `DYN-Paie` : Camille Perrot, Tom Hamon, Chloé Nédélec. `DYN-Tous-Comptables` : les 8 recrues du service Comptabilite. Si la liste est vide, relancez la commande après la pause.

**Q3** – Pourquoi écrire `"omptable"` et pas `"Comptable"` ? Ce groupe ne contiendra-t-il que des comptables ? Pensez aux fonctions des salariés de l'AD (`donnees/annuaire-ad.csv`), qui arriveront dans le cloud au TP 04.

**Q4** – `SG-Comptables` et `DYN-Tous-Comptables` contiennent aujourd'hui les mêmes 8 personnes. Qu'est-ce qui les distinguera dans six mois ?

## Pause (15h15 – 15h30)

## Étape 5 – Le script creer-groupes.ps1 (12 min)

Brumea veut pouvoir recréer ses groupes à l'identique (nouveau tenant, cabinet racheté). Copiez le squelette :

```powershell
Copy-Item tp\02-utilisateurs-groupes\creer-groupes.ps1 scripts\
notepad scripts\creer-groupes.ps1
```

Remplacez les `throw "TODO : …"` : la définition de `LIC-Entra-P2`, règle `(user.accountEnabled -eq true) -and (user.userType -eq "Member")` ; la création d'un groupe Microsoft 365 ; la création d'un groupe dynamique ; l'ajout d'un membre. Puis :

```powershell
.\scripts\creer-groupes.ps1 -Domaine $Domaine
```

**Résultat attendu** :

```
Groupe              Type      Etat        Ajoutes Introuvables
------              ----      ----        ------- ------------
SG-Comptables       Securite  existe déjà       0
Equipe-Lorient      M365      existe déjà       0
SG-SSPR-Pilote      Securite  créé              4
DYN-Paie            Dynamique existe déjà       0
DYN-Tous-Comptables Dynamique existe déjà       0
LIC-Entra-P2        Dynamique créé              0
```

Les 4 membres de `SG-SSPR-Pilote` sont les recrues du cabinet de Rennes. Relancez le script : tout est `existe déjà`, `0` ajouté.

**Q5** – Le script retrouve les groupes par leur nom. Quel est le risque ? Comment Entra ID se comporte-t-il si on crée deux groupes avec le même nom ?

## Étape 6 – La licence par groupe (15 min)

**Identité > Facturation > Licences > Tous les produits**, cliquez sur **Microsoft Entra ID P2**, puis **+ Attribuer**. **Ajouter des utilisateurs et des groupes** : choisissez `LIC-Entra-P2`. **Suivant : Options d'attribution** : laissez tous les services **Activé**. **Vérifier + attribuer**, puis **Attribuer**.

Ouvrez **Groupes > LIC-Entra-P2 > Licences**. **Résultat attendu** : la licence Microsoft Entra ID P2, avec l'état **Actif** ; un bandeau indique que le traitement est en cours, puis **Toutes les licences ont été attribuées** (quelques minutes, une fois le groupe dynamique calculé).

```powershell
Get-MgUser -UserId "l.corre@$Domaine" -Property DisplayName, UsageLocation, LicenseAssignmentStates |
    Select-Object DisplayName, UsageLocation -ExpandProperty LicenseAssignmentStates |
    Select-Object DisplayName, UsageLocation, SkuId, AssignedByGroup, State, Error
(Get-MgGroup -Filter "displayName eq 'LIC-Entra-P2'").Id
```

**Résultat attendu** : `AssignedByGroup` = l'Id du groupe `LIC-Entra-P2` (le même que la seconde commande), `State` = `Active`, `Error` = `None`. Si rien ne s'affiche, le groupe n'est pas encore calculé : faites l'étape 7 et revenez.

> **Piège – le pays d'utilisation et la licence par groupe.** Avec une licence par groupe, un compte sans `UsageLocation` reçoit le pays du tenant (France ici) au lieu d'échouer. Mais un compte d'un autre pays (un consultant basé en Belgique) recevrait des services peut-être non disponibles chez lui : renseignez toujours `UsageLocation`.

**Q6** – Pourquoi une licence par groupe dynamique est-elle plus sûre qu'une attribution à la main ? Que devient la licence d'une recrue dont on désactive le compte en fin de saison ?

## Étape 7 – Compte de service ou identité managée (20 min)

Le logiciel de sauvegarde de Brumea utilise un compte de service AD :

```powershell
Get-ADUser svc-sauvegarde -Properties Description, PasswordNeverExpires, PasswordLastSet, LastLogonDate |
    Select-Object SamAccountName, Description, PasswordNeverExpires, PasswordLastSet, LastLogonDate
```

**Résultat attendu** : `Description` = `Compte de service du logiciel de sauvegarde (mot de passe connu de 3 personnes)`, `PasswordNeverExpires` = `True`.

Brumea va sauvegarder une partie de ses données dans Azure. Le script qui le fera tournera dans Azure : il aura une **identité managée**, sans mot de passe. Créez-la avec Azure CLI (reconnectez-vous si la session du TP 00 a expiré : `az login --tenant $Tenant --allow-no-subscriptions`) :

```powershell
az account show --query "{abonnement:name, tenant:tenantId}" -o table
az group create --name rg-brumea-identites --location francecentral --query "{nom:name, etat:properties.provisioningState}" -o table
az identity create --name id-brumea-sauvegarde --resource-group rg-brumea-identites --query "{nom:name, clientId:clientId, principalId:principalId}" -o table
```

**Résultat attendu** : l'abonnement du lab ; `rg-brumea-identites` `Succeeded` ; l'identité avec un `clientId` et un `principalId` (deux GUID).

Elle existe aussi dans Entra ID, comme principal de service :

```powershell
Get-MgServicePrincipal -Filter "displayName eq 'id-brumea-sauvegarde'" -Property DisplayName, ServicePrincipalType, AppId, Id |
    Select-Object DisplayName, ServicePrincipalType, AppId, Id
```

**Résultat attendu** : `ServicePrincipalType` = `ManagedIdentity`, `AppId` = le `clientId` d'Azure CLI, `Id` = le `principalId`.

Dans le portail : **Identité > Applications > Applications d'entreprise**, filtre **Type d'application** = **Identités managées** : `id-brumea-sauvegarde` apparaît. Ouvrez-la : pas d'onglet **Certificats et secrets**.

**Q7** – Comparez `svc-sauvegarde` et `id-brumea-sauvegarde` : où est le secret, qui le connaît, qui le change, que se passe-t-il quand un des trois administrateurs quitte Brumea ? Quel est l'équivalent d'une identité managée dans l'AD ?

**Q8** – Identité managée attribuée par le système ou par l'utilisateur : laquelle avons-nous créée ? Dans quel cas choisir l'autre ?

## Étape 8 – La réinitialisation du mot de passe en libre-service (28 min)

**Activer SSPR pour le pilote.** **Protection > Réinitialisation du mot de passe** :

1. **Propriétés** : **Réinitialisation de mot de passe en libre-service activée** = **Sélectionné**, **Sélectionner un groupe** = `SG-SSPR-Pilote`. **Enregistrer**.
2. **Méthodes d'authentification** : **Nombre de méthodes requises pour la réinitialisation** = **2**. **Méthodes disponibles pour les utilisateurs** : cochez **Notification de l'application mobile**, **Code de l'application mobile**, **E-mail**, **Téléphone mobile** ; décochez **Questions de sécurité** et **Téléphone de bureau**. **Enregistrer**.
3. **Inscription** : **Exiger l'inscription des utilisateurs lors de la connexion** = **Oui**, **Nombre de jours avant que les utilisateurs soient invités à reconfirmer leurs informations d'authentification** = **180**. **Enregistrer**.
4. **Notifications** : **Notifier les utilisateurs lors de la réinitialisation du mot de passe** = **Oui**. **Enregistrer**.

> Si la page **Méthodes d'authentification** indique que les méthodes se gèrent désormais dans la **stratégie des méthodes d'authentification**, réglez seulement le nombre de méthodes (2) : la migration vers cette stratégie est l'objet du TP 06.

**La première connexion de Léa.** Récupérez son mot de passe temporaire :

```powershell
Import-Csv (Join-Path ([Environment]::GetFolderPath("MyDocuments")) "recrues-mots-de-passe.csv") | Where-Object UPN -like "l.corre@*"
```

Ouvrez une fenêtre **InPrivate** d'Edge, allez sur <https://myaccount.microsoft.com>, connectez-vous avec `l.corre@brumeaNN.<domaine-du-lab>` et le mot de passe temporaire.

**Résultat attendu**, dans l'ordre :
1. **Mettre à jour votre mot de passe** : choisissez un nouveau mot de passe (notez-le).
2. **Plus d'informations requises** puis **Suivant** : l'assistant d'inscription combinée demande Microsoft Authenticator. Ajoutez le compte de Léa dans l'application de votre téléphone (scan du QR code), validez la notification de test.
3. Il demande une seconde méthode, car SSPR en exige 2 : un numéro de téléphone (SMS) ou une adresse e-mail personnelle. Si vous ne voulez pas donner votre numéro, utilisez une adresse e-mail à laquelle vous avez accès.
4. La page **Mon compte** de Léa s'affiche. Fermez la fenêtre InPrivate.

**Léa a oublié son mot de passe.** Nouvelle fenêtre **InPrivate**, <https://aka.ms/sspr>. Saisissez `l.corre@…` et les caractères de l'image, **Suivant**. Validez les deux méthodes (notification Authenticator, puis code reçu par SMS ou e-mail), choisissez un nouveau mot de passe.

**Résultat attendu** : `Votre mot de passe a été réinitialisé`, et un courriel de notification si Léa a une boîte (pas ici, sans licence Exchange).

Vérifiez dans le journal : **Protection > Réinitialisation du mot de passe > Journaux d'audit** : une ligne **Reset password (self-service)** pour Léa, résultat **Succès**.

Essayez enfin avec une recrue hors du pilote : **InPrivate**, <https://aka.ms/sspr>, `m.quere@…`. **Résultat attendu** : un message indiquant que l'administrateur n'a pas activé la réinitialisation pour ce compte.

**Q9** – Les administrateurs (comme `admin`) peuvent-ils utiliser SSPR alors qu'ils ne sont pas dans `SG-SSPR-Pilote` ? Avec quelles règles ?

**Q10** – Les comptes synchronisés depuis l'AD (TP 04) pourront-ils utiliser SSPR ? Que faut-il de plus ?

## Questions de fin

**Q11** – Le fichier `recrues-mots-de-passe.csv` contient 12 mots de passe en clair. Qu'en faire ? Quelle méthode, vue au TP 06, éviterait complètement d'envoyer un mot de passe à une recrue ?

**Q12** – En fin de saison, que faut-il faire des comptes des recrues ? Désactiver ou supprimer, et pourquoi ?

## Fin du TP

Ne supprimez rien : les 12 recrues, les 6 groupes, la licence par groupe, l'identité managée et SSPR servent aux TP suivants (méthodes d'authentification, accès conditionnel, rôles, applications, PIM, journaux). Le compte `test.licence` reste 30 jours dans **Utilisateurs supprimés** : laissez-le.

Gardez le fichier `recrues-mots-de-passe.csv` jusqu'au TP 06 (on s'en sert pour d'autres recrues), puis supprimez-le.

## Bonus

- Ajoutez à `scripts/creer-groupes.ps1` un commutateur `-AttribuerLicence` qui attribue la licence `AAD_PREMIUM_P2` au groupe `LIC-Entra-P2` avec `Set-MgGroupLicense` (scope supplémentaire : `LicenseAssignment.ReadWrite.All`), sans erreur si elle est déjà attribuée.
- Ajoutez à `scripts/creer-recrues.ps1` la date d'arrivée (`-EmployeeHireDate`). Quel scope supplémentaire faut-il (`User-LifeCycleInfo.ReadWrite.All`), et pourquoi Microsoft l'a-t-il séparé ?
- Dans **Groupes > DYN-Paie > Membres dynamiques**, modifiez la règle en `(user.department -eq "Paie") -and (user.accountEnabled -eq true)`.
- `az role assignment list --assignee <principalId> --all -o table` : l'identité managée n'a encore aucun droit. On lui en donnera au TP 09 (RBAC Azure).
