# TP 07 – Accès conditionnel

| Durée | Branche | Correction |
|-------|---------|------------|
| 95 min : 35 min (11h55 – 12h30), déjeuner, puis 60 min (13h30 – 14h30) | `tp-07-acces-conditionnel` | `solutions/07-acces-conditionnel/` (`README.md`, `scripts/`, `ac/`) |

Le déjeuner coupe le TP après l'étape 4 : à 12h30, la stratégie `CA001` doit être **activée**, pour que les administrateurs ne restent pas sans MFA pendant la pause.

## L'incident

> Lundi, 8h40. Inès Haddad ouvre le journal de connexion : samedi à 23h17, une connexion réussie au compte de Kévin Le Floch, depuis le Vietnam. Brumea n'a aucun client hors de France. « La MFA du TP 06, c'est bien, mais rien n'oblige personne à s'en servir. » Yannick Morvan se souvient de son ancien employeur : un administrateur avait activé une règle « tout le monde en MFA » un vendredi soir, sans s'exclure lui-même ni prévoir de compte de secours. Il avait fallu trois jours et le support Microsoft pour récupérer le tenant.

## Objectifs

- Remplacer la sécurité par défaut par des stratégies d'accès conditionnel nommées et documentées.
- Créer et tester deux comptes de secours, exclus de toutes les stratégies.
- Construire une stratégie : utilisateurs, ressources cibles, conditions (réseau, applications clientes), contrôles d'octroi.
- Passer toujours par le mode **Rapport uniquement**, l'outil **What If** et le journal de connexion avant d'activer.
- Exporter les stratégies en JSON pour les versionner dans Git.

## Point de départ

Sur SRV01, dans PowerShell 7 (`pwsh`) :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-07-acces-conditionnel
$NN      = "01"                               # votre numéro de participant
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"       # remplacez <domaine-du-lab>
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "User.ReadWrite.All", "RoleManagement.ReadWrite.Directory", `
    "Policy.Read.All", "Policy.ReadWrite.ConditionalAccess", "Application.Read.All", "Group.Read.All"
Get-MgContext | Select-Object Account, TenantId
```

**Résultat attendu** : `Account` = `admin@brumeaNN.onmicrosoft.com`. Si une fenêtre de consentement s'affiche, cochez « Consentement pour le compte de votre organisation » et acceptez : les autorisations `Policy.ReadWrite.ConditionalAccess` sont nouvelles.

`scripts/` contient les scripts des TP précédents. `tp/07-acces-conditionnel/exporter-politiques-ac.ps1` est le squelette de l'étape 10.

Les portails : le **Centre d'administration Microsoft Entra** (<https://entra.microsoft.com>), connecté en `admin@brumeaNN.onmicrosoft.com`. Selon la version du portail, le menu **Protection** peut apparaître sous **Entra ID** : en cas de doute, tapez « Accès conditionnel » dans la zone de recherche en haut de la page.

> **La règle d'or de ce TP : ne vous enfermez jamais dehors.** Toute stratégie exclut `secours01` et `secours02`. Toute stratégie naît en **Rapport uniquement**. Avant d'activer, gardez un second onglet InPrivate ouvert et connecté en administrateur : si l'activation vous bloque, c'est par lui (ou par `secours01`) que vous repasserez la stratégie en **Désactivé**.

## Étapes

### Étape 1 – Désactiver la sécurité par défaut (4 min)

La sécurité par défaut (activée au TP 01) et l'accès conditionnel ne peuvent pas coexister : le portail refuse d'activer une stratégie tant que la sécurité par défaut est active.

1. **Identité** > **Vue d'ensemble** > onglet **Propriétés** > lien **Gérer les paramètres de sécurité par défaut** (en bas de la page).
2. **Sécurité par défaut** : **Désactivé (non recommandé)**.
3. Raison : **Mon organisation prévoit d'utiliser l'accès conditionnel**. Cliquez sur **Enregistrer**, puis confirmez **Désactiver**.

Vérifiez en PowerShell :

```powershell
Get-MgPolicyIdentitySecurityDefaultEnforcementPolicy | Select-Object DisplayName, IsEnabled
```

**Résultat attendu** : `IsEnabled` = `False`.

**Q1** – À partir de cet instant et jusqu'à l'étape 4, qu'est-ce qui oblige encore un administrateur à faire de la MFA ? Pourquoi faut-il aller vite entre cette étape et l'activation de `CA001` ?

### Étape 2 – Deux comptes de secours (14 min)

Les comptes de secours (*break glass*) servent quand plus personne ne peut se connecter : stratégie mal réglée, panne de la MFA, administrateur parti. Ils sont **cloud uniquement** (jamais synchronisés depuis l'AD), en `onmicrosoft.com` (ils ne dépendent ni d'un domaine personnalisé ni d'un DNS), **administrateurs généraux permanents**, et exclus de toutes les stratégies.

```powershell
$Secours = foreach ($n in "01", "02") {
    $mdp = -join ((48..57) + (65..90) + (97..122) + (33, 35, 37, 42, 43, 45, 61, 63) | Get-Random -Count 24 | ForEach-Object { [char]$_ })
    $u = New-MgUser -DisplayName "Compte de secours $n" -UserPrincipalName "secours$n@$Tenant" -MailNickname "secours$n" `
        -AccountEnabled -UsageLocation "FR" -PasswordPolicies "DisablePasswordExpiration" `
        -PasswordProfile @{ Password = $mdp; ForceChangePasswordNextSignIn = $false }
    New-MgRoleManagementDirectoryRoleAssignment -PrincipalId $u.Id -DirectoryScopeId "/" `
        -RoleDefinitionId "62e90394-69f5-4237-9190-012177145e10" | Out-Null     # Administrateur général
    Write-Host "secours$n@$Tenant  mot de passe : $mdp" -ForegroundColor Yellow
    $u
}
$Secours | Select-Object UserPrincipalName, Id
```

**Résultat attendu** : deux lignes jaunes avec un mot de passe de 24 caractères, puis les deux comptes et leur `Id`.

> **Piège** : le mot de passe ne s'affiche qu'une fois. Copiez les deux lignes jaunes dans le Bloc-notes et enregistrez le fichier sur le bureau de SRV01 (`secours.txt`). C'est acceptable sur un lab ; en production, le mot de passe est imprimé, coupé en deux et rangé dans deux coffres distincts, et la méthode forte est une clé FIDO2.

> Si `New-MgUser` répond `Request_BadRequest ... userPrincipalName already exists`, les comptes existent déjà (TP relancé) : récupérez-les avec `$Secours = Get-MgUser -Filter "startswith(userPrincipalName,'secours')"`.

**Testez chaque compte** (un compte de secours jamais testé n'est pas un compte de secours) :

1. Ouvrez une fenêtre **InPrivate** d'Edge (Ctrl+Maj+N), allez sur <https://entra.microsoft.com>, connectez-vous en `secours01@brumeaNN.onmicrosoft.com` avec son mot de passe.
2. Microsoft impose la MFA pour accéder aux portails d'administration (Azure, Entra, Intune), indépendamment de l'accès conditionnel : l'écran **Plus d'informations requises** s'affiche. Inscrivez Microsoft Authenticator sur votre téléphone (comme au TP 06), puis terminez la connexion.
3. Vérifiez en haut à droite que vous êtes `Compte de secours 01`, ouvrez **Identité** > **Rôles et administrateurs** > **Rôles et administrateurs** > **Administrateur général** : les deux comptes de secours y figurent.
4. Fermez la fenêtre InPrivate. Recommencez avec `secours02`.

**Q2** – Pourquoi deux comptes et pas un ? Pourquoi pas un compte synchronisé depuis l'AD, ou un compte en `@brumeaNN.<domaine-du-lab>` ? À quelle fréquence faut-il refaire ce test ?

### Étape 3 – L'emplacement nommé `Pays-autorises` (7 min)

Avant de bloquer des pays, regardez d'où vous vous connectez réellement : **Identité** > **Surveillance et intégrité** > **Journaux de connexion**, ouvrez votre dernière connexion, onglet **Emplacement**. Notez le pays. Si les VM du lab sont hébergées dans un centre de données hors de France (Pays-Bas, Irlande…), c'est ce pays qui apparaît, et il **doit** figurer dans la liste ci-dessous, sinon `CA003` vous bloquera.

1. **Protection** > **Accès conditionnel** > **Emplacements nommés** > **+ Emplacement des pays**.
2. Nom : `Pays-autorises`.
3. **Déterminer l'emplacement par** : **Adresse IP (IPv4 et IPv6 uniquement)**.
4. Cochez : **France**, **Belgique**, **Luxembourg**, **Allemagne**, **Suisse**, **Italie**, **Espagne**, **Andorre**, **Monaco**, plus le pays noté plus haut s'il n'y est pas.
5. Laissez **décochée** la case **Inclure les pays/régions inconnus**. Cliquez sur **Créer**.

```powershell
Get-MgIdentityConditionalAccessNamedLocation | Select-Object DisplayName, Id,
    @{ n = "Pays"; e = { $_.AdditionalProperties.countriesAndRegions -join "," } }
```

**Résultat attendu** : `Pays-autorises` avec `FR,BE,LU,DE,CH,IT,ES,AD,MC` (dans un ordre quelconque).

**Q3** – Que signifierait la case « Inclure les pays/régions inconnus » cochée, pour une stratégie qui bloque tout **sauf** cet emplacement ? D'où vient l'adresse IP d'un salarié en télétravail derrière le VPN de Brumea ?

### Étape 4 – `CA001-Tous-MFA-Admins` (10 min)

1. **Protection** > **Accès conditionnel** > **Stratégies** > **+ Nouvelle stratégie**.
2. **Nom** : `CA001-Tous-MFA-Admins`.
3. **Utilisateurs** > onglet **Inclure** > **Sélectionner des utilisateurs et des groupes** > cochez **Rôles d'annuaire**, puis sélectionnez :
   **Administrateur général**, **Administrateur de rôle privilégié**, **Administrateur de la sécurité**, **Administrateur de l'accès conditionnel**, **Administrateur d'utilisateurs**, **Administrateur du support technique**, **Administrateur d'authentification**, **Administrateur d'authentification privilégié**, **Administrateur d'applications**, **Administrateur d'applications cloud**, **Administrateur Exchange**, **Administrateur SharePoint**, **Administrateur de facturation**, **Administrateur d'identités hybrides**.
4. Onglet **Exclure** > **Utilisateurs et groupes** > sélectionnez `Compte de secours 01` et `Compte de secours 02`.
5. **Ressources cibles** > **Inclure** > **Toutes les ressources (anciennement « Toutes les applications cloud »)**.
6. **Accorder** > **Accorder l'accès** > cochez **Exiger l'authentification multifacteur** > **Sélectionner**.
7. **Activer la stratégie** : **Rapport uniquement** > **Créer**.

Testez avec **What If** (outil détaillé à l'étape 8) : **Stratégies** > **What If** > **Utilisateur** : `admin@…` ; **Ressources cibles** : **Sélectionner des ressources** > `Office 365` ; **Pays** : `France` > **What If**. Attendu : `CA001-Tous-MFA-Admins` dans l'onglet **Stratégies qui s'appliqueront**, contrôle `Mfa`. Refaites avec `secours01` : `CA001` passe dans **Stratégies qui ne s'appliqueront pas**, raison **Utilisateurs et groupes**.

Vous avez inscrit la MFA du compte `admin` au TP 01 (sécurité par défaut) et au TP 06 : vous ne serez pas bloqué. Ouvrez `CA001-Tous-MFA-Admins`, passez **Activer la stratégie** à **Activé**, **Enregistrer**.

> Le portail affiche « Ne vous verrouillez pas ! » si la stratégie vous concerne : c'est normal, vous êtes administrateur et votre MFA est inscrite. Cochez **Je comprends que mon compte sera affecté par cette stratégie. Continuer quand même.**

**Q4** – Pourquoi cibler des **rôles d'annuaire** plutôt qu'un groupe « Administrateurs » ? Que se passera-t-il, au TP 11, pour un administrateur dont le rôle est seulement *éligible* (PIM) ?

> **12h30, déjeuner.** `CA001` est activée. Ne lancez rien d'autre avant la pause. Au retour, reconnectez-vous si PowerShell a perdu la session : relancez la commande `Connect-MgGraph` du point de départ (les variables `$NN`, `$Tenant`, `$Domaine` aussi si vous avez fermé la fenêtre), puis `$Secours = Get-MgUser -Filter "startswith(userPrincipalName,'secours')"`.

### Étape 5 – `CA002-Tous-MFA-Utilisateurs` en Rapport uniquement (8 min)

1. **+ Nouvelle stratégie**, nom `CA002-Tous-MFA-Utilisateurs`.
2. **Utilisateurs** > **Inclure** > **Tous les utilisateurs**.
3. **Exclure** > **Utilisateurs et groupes** : `Compte de secours 01`, `Compte de secours 02` ; cochez aussi **Rôles d'annuaire** > **Comptes de synchronisation d'annuaire** (le compte qu'Entra Connect a créé au TP 04 pour se connecter au tenant).
4. **Ressources cibles** > **Toutes les ressources**.
5. **Accorder** > **Exiger l'authentification multifacteur**.
6. **Rapport uniquement** > **Créer**.

Générez une connexion à observer : dans une fenêtre InPrivate, connectez-vous sur <https://myapps.microsoft.com> en `y.morvan@brumeaNN.<domaine-du-lab>` avec le mot de passe AD (`Brumea-Lab-2026!`, synchronisé par hachage au TP 04). La connexion réussit : la stratégie n'impose rien, elle observe. Fermez la fenêtre.

**Q5** – Qui, dans le tenant, sera concerné par `CA002` en plus des salariés ? Pourquoi exclure le rôle **Comptes de synchronisation d'annuaire** ?

### Étape 6 – `CA003-Bloquer-Pays-Non-Autorises` (9 min)

1. **+ Nouvelle stratégie**, nom `CA003-Bloquer-Pays-Non-Autorises`.
2. **Utilisateurs** : **Inclure** **Tous les utilisateurs** ; **Exclure** les deux comptes de secours et le rôle **Comptes de synchronisation d'annuaire**.
3. **Ressources cibles** : **Toutes les ressources**.
4. **Conditions** > **Réseau** (libellé **Emplacements** sur les portails plus anciens) > **Configurer** : **Oui** ; onglet **Inclure** : **Tout réseau ou emplacement** ; onglet **Exclure** : **Réseaux et emplacements sélectionnés** > `Pays-autorises`.
5. **Accorder** > **Bloquer l'accès**.
6. **Rapport uniquement** > **Créer**.

**Q6** – Pourquoi écrire « tout, sauf les pays autorisés » plutôt que « bloquer la liste des pays dangereux » ? Cette stratégie arrête-t-elle un attaquant qui passe par un VPN commercial situé à Paris ?

### Étape 7 – `CA004` et `CA005` en PowerShell (12 min)

Le portail est pratique pour apprendre ; PowerShell est reproductible. Les deux stratégies suivantes sont créées par Microsoft Graph, en **Rapport uniquement** (`enabledForReportingButNotEnforced`).

```powershell
$Secours    = Get-MgUser -Filter "startswith(userPrincipalName,'secours')"
$RoleSynchro = "d29b2b05-8046-44ba-8758-1e26182fcf32"      # Comptes de synchronisation d'annuaire

$ca004 = @{
    displayName   = "CA004-Bloquer-Authentification-Heritee"
    state         = "enabledForReportingButNotEnforced"
    conditions    = @{
        users          = @{ includeUsers = @("All"); excludeUsers = @($Secours.Id); excludeRoles = @($RoleSynchro) }
        applications   = @{ includeApplications = @("All") }
        clientAppTypes = @("exchangeActiveSync", "other")
    }
    grantControls = @{ operator = "OR"; builtInControls = @("block") }
}
New-MgIdentityConditionalAccessPolicy -BodyParameter $ca004 | Select-Object DisplayName, State, Id
```

**Résultat attendu** : `CA004-Bloquer-Authentification-Heritee  enabledForReportingButNotEnforced  <guid>`.

`CA005` exige, pour le service Paie (les bulletins contiennent des numéros de sécurité sociale), un appareil conforme Intune **ou** joint hybride (comme PC01 au TP 05). Elle cible le groupe dynamique `DYN-Paie` du TP 02.

```powershell
$Paie = Get-MgGroup -Filter "displayName eq 'DYN-Paie'"
$Paie | Select-Object DisplayName, Id, MembershipRule

$ca005 = @{
    displayName   = "CA005-Appareil-Conforme-ou-Joint-Hybride-Paie"
    state         = "enabledForReportingButNotEnforced"
    conditions    = @{
        users          = @{ includeGroups = @($Paie.Id); excludeUsers = @($Secours.Id) }
        applications   = @{ includeApplications = @("All") }
        clientAppTypes = @("all")
    }
    grantControls = @{ operator = "OR"; builtInControls = @("compliantDevice", "domainJoinedDevice") }
}
New-MgIdentityConditionalAccessPolicy -BodyParameter $ca005 | Select-Object DisplayName, State, Id
Get-MgIdentityConditionalAccessPolicy -All | Sort-Object DisplayName | Select-Object DisplayName, State
```

**Résultat attendu** : la règle `(user.department -eq "Paie")`, puis cinq stratégies, `CA001` en `enabled`, les quatre autres en `enabledForReportingButNotEnforced`. Il peut y avoir aussi des **stratégies gérées par Microsoft** (nom commençant par « Microsoft-managed » ou « Stratégie gérée par Microsoft ») : laissez-les.

> **Piège** : `Get-MgGroup` ne renvoie rien si `DYN-Paie` n'a pas été créé au TP 02. Créez-le avant de continuer (correction du TP 02, `scripts/creer-groupes.ps1`). Si `New-MgIdentityConditionalAccessPolicy` répond `403 Forbidden`, la session Graph n'a pas le droit `Policy.ReadWrite.ConditionalAccess` : relancez `Connect-MgGraph` du point de départ.

Ouvrez `CA005` dans le portail : retrouvez dans **Accorder** les deux cases cochées et **Exiger l'un des contrôles sélectionnés**. `domainJoinedDevice` est le nom, dans l'API, de « Exiger un appareil joint hybride Microsoft Entra ».

**Q7** – Qu'est-ce que l'authentification héritée, et pourquoi la MFA de `CA002` ne la protège-t-elle pas ? Pourquoi `CA005` restera-t-elle en Rapport uniquement à la fin du TP ?

### Étape 8 – L'outil What If (8 min)

**Protection** > **Accès conditionnel** > **Stratégies** > **What If**. Pour chaque ligne, renseignez les champs indiqués, laissez les autres vides, cliquez sur **What If**, et notez les stratégies de l'onglet **Stratégies qui s'appliqueront** (la colonne d'état indique celles en Rapport uniquement).

| Cas | Utilisateur | Ressources cibles | Autres champs |
|-----|-------------|-------------------|---------------|
| A | `y.morvan` | Office 365 | Pays : France |
| B | `y.morvan` | Office 365 | Pays : Brésil |
| C | `secours01` | Office 365 | Pays : Brésil |
| D | `p.tanguy` | Office 365 | Pays : France, Plateforme d'appareil : Windows |
| E | `y.morvan` | Office 365 | Application cliente : Exchange ActiveSync |

**Q8** – Remplissez le tableau (stratégies appliquées, contrôle). Pour le cas C, quelle raison l'onglet **Stratégies qui ne s'appliqueront pas** donne-t-il ?

### Étape 9 – Lire le journal, puis activer (14 min)

1. **Identité** > **Surveillance et intégrité** > **Journaux de connexion**. Filtre **Utilisateur** : `y.morvan`. Ouvrez la connexion de l'étape 5.
2. Onglet **Accès conditionnel** : les stratégies activées (`CA001` n'y figure pas : y.morvan n'a pas de rôle d'administrateur).
3. Onglet **Rapport uniquement** : `CA002` avec le résultat **Rapport uniquement : échec** (la MFA aurait été exigée et n'a pas été faite) ; `CA003`, `CA004` avec **Rapport uniquement : non appliqué**.

> **Délai** : une connexion met de 2 à 15 minutes à apparaître dans le journal. Si celle de y.morvan n'y est pas encore, ouvrez la vôtre (`admin`) : `CA001` y est dans l'onglet **Accès conditionnel**, les autres dans **Rapport uniquement**. Le cas de y.morvan reste visible à la correction.

**Q9** – Quels résultats possibles avez-vous vus dans l'onglet **Rapport uniquement** ? Que vérifier, sur plusieurs jours de journal, avant d'activer `CA002` chez Brumea (450 salariés) ?

Activez maintenant, une stratégie à la fois, en gardant ouvert un onglet InPrivate connecté en `admin` (votre filet de sécurité) :

| Stratégie | Nouvel état | Vérification juste après |
|-----------|-------------|--------------------------|
| `CA002-Tous-MFA-Utilisateurs` | **Activé** | InPrivate, `y.morvan` sur myapps : la MFA est demandée (ou l'inscription, s'il n'a pas de méthode). Fermez. |
| `CA003-Bloquer-Pays-Non-Autorises` | **Activé** | Rechargez le portail dans l'onglet de secours : il répond toujours. |
| `CA004-Bloquer-Authentification-Heritee` | **Activé** | Aucune : le lab n'utilise pas de client hérité. |
| `CA005-Appareil-Conforme-ou-Joint-Hybride-Paie` | reste en **Rapport uniquement** | — |

Pour chaque ligne : ouvrez la stratégie, **Activer la stratégie** > **Activé** > **Enregistrer**.

> **Si vous êtes bloqué** (« Vous ne pouvez pas accéder à cette ressource », code `53003`) : dans l'onglet de secours, ou en InPrivate avec `secours01`, repassez la stratégie fautive en **Désactivé**, puis cherchez la cause dans l'onglet **Accès conditionnel** de la connexion refusée.

```powershell
Get-MgIdentityConditionalAccessPolicy -All | Sort-Object DisplayName | Select-Object DisplayName, State
```

**Résultat attendu** : `CA001` à `CA004` en `enabled`, `CA005` en `enabledForReportingButNotEnforced`.

### Étape 10 – Exporter les stratégies en JSON (9 min)

Une stratégie modifiée par erreur dans le portail ne laisse qu'une ligne dans le journal d'audit. Inès veut l'état de référence dans Git.

```powershell
Copy-Item tp\07-acces-conditionnel\exporter-politiques-ac.ps1 scripts\
notepad scripts\exporter-politiques-ac.ps1
```

Complétez les trois `TODO` (chacun s'arrête avec `throw "TODO : …"` tant qu'il n'est pas fait) :

| TODO | À écrire |
|------|----------|
| 1 | Lire toutes les stratégies avec `Invoke-MgGraphRequest -Method GET -Uri "v1.0/identity/conditionalAccess/policies"` et suivre `@odata.nextLink` |
| 2 | Retirer de chaque stratégie les champs propres au tenant ou à l'instant : `id`, `templateId`, `createdDateTime`, `modifiedDateTime` |
| 3 | Écrire `ac/<displayName>.json` (fonction `Ecrire-Json` fournie) |

```powershell
.\scripts\exporter-politiques-ac.ps1
Get-ChildItem ac
Get-Content ac\CA004-Bloquer-Authentification-Heritee.json
```

**Résultat attendu** : `5 stratégie(s) et 1 emplacement(s) exportés dans C:\formation\ac` (davantage s'il existe des stratégies gérées par Microsoft : elles sont exportées aussi), puis six fichiers au moins (`CA001-….json` à `CA005-….json` et `emplacement-Pays-autorises.json`), et un JSON lisible qui commence par `"conditions"` (clés triées par ordre alphabétique).

```powershell
git status --short ac
```

Les fichiers apparaissent en `??` : ils sont prêts à être commités. Ne commitez pas pendant le TP (le `git stash -u` du TP suivant les mettrait de côté) ; la correction contient la version attendue dans `solutions/07-acces-conditionnel/ac/`.

**Q10** – Les identifiants des comptes de secours sont restés dans les fichiers. Que faudrait-il changer pour réimporter `CA004` dans un autre tenant ?

## Questions de fin

11. Un utilisateur est concerné par trois stratégies activées : l'une exige la MFA, l'autre un appareil conforme, la troisième bloque. Que se passe-t-il ? Dans quel ordre les stratégies sont-elles évaluées ?
12. Relisez l'incident : quelles précautions de ce TP auraient évité à l'ancien employeur de Yannick ses trois jours de panne ?
13. Le tenant contient peut-être des **stratégies gérées par Microsoft**. Qui les crée, dans quel état, et faut-il en exclure les comptes de secours ?

## Fin du TP

Ne supprimez rien : les comptes de secours, `Pays-autorises` et les cinq stratégies servent aux TP 08 à 13. Gardez le fichier `secours.txt` sur le bureau de SRV01 jusqu'à la fin de la formation.

```powershell
Get-MgIdentityConditionalAccessPolicy -All | Sort-Object DisplayName | Select-Object DisplayName, State
Get-MgUser -Filter "startswith(userPrincipalName,'secours')" | Select-Object UserPrincipalName
```

## Bonus

- Créez `CA008-Session-Admins` (rapport uniquement) : pour les rôles d'annuaire de `CA001`, une **fréquence de connexion** de 4 heures (onglet **Session**) et **Session de navigateur persistante** : **Jamais persistante**.
- Remplacez dans `CA001` le contrôle **Exiger l'authentification multifacteur** par **Exiger la force d'authentification** > **MFA résistante à l'hameçonnage**. Que se passe-t-il, dans What If, pour un administrateur qui n'a qu'Authenticator ?
- Réimportez un export : `Invoke-MgGraphRequest -Method POST -Uri "v1.0/identity/conditionalAccess/policies" -Body ((Get-Content ac\CA004-Bloquer-Authentification-Heritee.json -Raw) -replace '"CA004-', '"CA904-')`, vérifiez qu'elle apparaît, puis supprimez `CA904-…` dans le portail.
- Ouvrez **Protection** > **Accès conditionnel** > **Vue d'ensemble** > onglet **Couverture** : quelles applications ont été utilisées sans aucune stratégie ?
