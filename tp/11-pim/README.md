# TP 11 – Privileged Identity Management

| Durée | Branche | Correction |
|-------|---------|------------|
| 70 min : 40 min (11h50 – 12h30), déjeuner, puis 30 min (13h30 – 14h00) | `tp-11-pim` | `solutions/11-pim/` (`README.md` et `scripts/`) |

Le déjeuner coupe le TP après l'étape 5 : Yannick active son rôle pour 2 heures juste avant la pause, et vous le retrouverez actif au retour.

## L'incident

> Jeudi, 11h30. Dans le tenant de production, Inès a compté **sept** administrateurs généraux permanents : deux anciens du prestataire, le stagiaire, Yannick, son adjoint, elle-même « au cas où », et un compte générique `admin365`. Ce matin, l'un des comptes du prestataire a saisi son mot de passe et sa MFA sur une fausse page Microsoft : la session a été révoquée à temps. L'assureur pose sa dernière question : « Vos administrateurs disposent-ils de leurs droits en permanence ? »

## Objectifs

- Comprendre **éligible** et **actif**, et l'activation juste-à-temps.
- Régler l'activation d'un rôle : durée, MFA, justification, approbation.
- Rendre Yannick éligible à deux rôles, et lui faire activer l'un d'eux.
- Lire l'audit et les alertes de PIM ; convertir une attribution permanente en éligible.
- Lancer une révision d'accès (démonstration).

## Point de départ

Sur SRV01, dans PowerShell 7 (`pwsh`) :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-11-pim
$NN      = "01"
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "User.Read.All", "Directory.Read.All", "RoleManagement.ReadWrite.Directory", `
    "RoleEligibilitySchedule.ReadWrite.Directory", "RoleAssignmentSchedule.ReadWrite.Directory", "UserAuthenticationMethod.ReadWrite.All"
function Nouveau-Tap([string] $Upn) {
    $t = New-MgUserAuthenticationTemporaryAccessPassMethod -UserId $Upn -BodyParameter @{ lifetimeInMinutes = 120; isUsableOnce = $false }
    "$Upn  TAP : $($t.TemporaryAccessPass)"
}
$Yannick   = Get-MgUser -Filter "displayName eq 'Yannick Morvan'"
$Ines      = Get-MgUser -Filter "displayName eq 'Inès Haddad'"
$Stagiaire = Get-MgUser -UserId "stagiaire.it@$Tenant"
Get-MgSubscribedSku | Select-Object SkuPartNumber
```

**Résultat attendu** : `AAD_PREMIUM_P2` dans la liste. PIM exige la licence **Microsoft Entra ID P2** (l'essai suffit) pour chaque utilisateur éligible et chaque approbateur.

`scripts/` contient les scripts des TP précédents, dont `inventaire-roles.ps1` (TP 09). `tp/11-pim/attributions-pim.ps1` est le squelette de l'étape 9. Le TAP dure ici 2 heures : celui de Yannick doit tenir pendant le déjeuner.

Le portail : **Identité** > **Gouvernance des identités** > **Privileged Identity Management** (ou cherchez « Privileged Identity Management » dans la zone de recherche). Le menu de gauche distingue **Tâches** (**Mes rôles**, **Approuver les demandes**, **Revoir l'accès**) et **Gérer** (**Rôles Microsoft Entra**, **Groupes**, **Ressources Azure**).

## Étapes

### Étape 1 – Premier tour de PIM (4 min)

**Privileged Identity Management** > **Rôles Microsoft Entra** > **Vue d'ensemble** : nombre d'attributions éligibles, actives, et l'encadré des alertes. Puis **Gérer** > **Rôles** : la liste des rôles, et pour chacun ses attributions.

**Q1** – Avec vos mots : quelle différence entre une attribution **éligible** et une attribution **active** ? Et entre « active permanente » et « active jusqu'au … » ?

### Étape 2 – Ce qui est permanent aujourd'hui (6 min)

```powershell
.\scripts\inventaire-roles.ps1
```

**Résultat attendu** : le tableau du TP 09 : `Global Administrator` (admin, secours01, secours02), `Helpdesk Administrator` et `Brumea - Lecteur des applications` (stagiaire.it), `User Administrator` sur `UA-Cabinet-Vannes` (Sophie), `Global Reader` (Inès), `Directory Synchronization Accounts`. Toutes ces attributions sont actives et permanentes.

Dans le portail : **Rôles Microsoft Entra** > **Attributions** > onglet **Attributions actives** : colonne **Heure de fin** = **Permanent** partout.

**Q2** – Lesquelles de ces attributions doivent rester permanentes, et pourquoi ? Lesquelles convertir en éligibles ?

### Étape 3 – Régler l'activation de trois rôles (10 min)

**Rôles Microsoft Entra** > **Paramètres**, recherchez le rôle, cliquez dessus, puis **Modifier**.

**Administrateur d'utilisateurs** :

| Onglet | Paramètre | Valeur |
|--------|-----------|--------|
| **Activation** | **Durée maximale d'activation (heures)** | `2` |
| | **Lors de l'activation, exiger** | **Authentification multifacteur Microsoft Entra** |
| | **Exiger une justification lors de l'activation** | coché |
| | **Exiger une approbation pour activer** | décoché |
| **Attribution** | **Autoriser une attribution éligible permanente** | décoché ; **Faire expirer les attributions éligibles après** : **1 an** |
| | **Exiger une authentification multifacteur sur l'attribution active** | coché |

**Mettre à jour**. Faites de même pour **Administrateur de l'accès conditionnel**.

**Administrateur général** : les mêmes réglages, et en plus, onglet **Activation** : **Exiger une approbation pour activer** coché > **Sélectionner des approbateurs** > `Inès Haddad` > **Sélectionner**. **Mettre à jour**.

> Selon la version du portail, **Lors de l'activation, exiger** propose aussi **Contexte d'authentification de l'accès conditionnel** : il permet d'exiger, via une stratégie d'accès conditionnel, une MFA résistante à l'hameçonnage ou un appareil conforme à l'activation. Gardez **Authentification multifacteur Microsoft Entra** pour ce TP.

**Q3** – `CA001` exige déjà la MFA pour les administrateurs. À quoi sert la MFA **à l'activation** ? Pourquoi une approbation pour Administrateur général seulement ?

### Étape 4 – Yannick éligible à deux rôles (10 min)

**Dans le portail**, pour **Administrateur d'utilisateurs** :

1. **Rôles Microsoft Entra** > **Rôles** > **Administrateur d'utilisateurs** > **+ Ajouter des attributions**.
2. **Sélectionner un ou plusieurs membres** > `Yannick Morvan` > **Sélectionner** > **Suivant**.
3. **Type d'attribution** : **Éligible** ; **Début** : aujourd'hui ; **Fin** : dans 3 mois ; **Attribuer**.

**En PowerShell**, pour **Administrateur de l'accès conditionnel** :

```powershell
$demande = @{
    action           = "adminAssign"
    justification    = "Yannick gère les stratégies d'accès conditionnel"
    principalId      = $Yannick.Id
    roleDefinitionId = "b1be1c3e-b65d-4f19-8427-f6fa0d97feb9"      # Administrateur de l'accès conditionnel
    directoryScopeId = "/"
    scheduleInfo     = @{
        startDateTime = (Get-Date).ToUniversalTime().ToString("o")
        expiration    = @{ type = "afterDuration"; duration = "P90D" }
    }
}
New-MgRoleManagementDirectoryRoleEligibilityScheduleRequest -BodyParameter $demande | Select-Object Action, Status
Get-MgRoleManagementDirectoryRoleEligibilitySchedule -All -Filter "principalId eq '$($Yannick.Id)'" -ExpandProperty RoleDefinition |
    Select-Object @{ n = "Role"; e = { $_.RoleDefinition.DisplayName } }, @{ n = "Fin"; e = { $_.ScheduleInfo.Expiration.EndDateTime } }
```

**Résultat attendu** : `adminAssign  Provisioned`, puis deux lignes : `User Administrator` et `Conditional Access Administrator`, chacune avec une date de fin dans 3 mois environ.

> Si la demande répond `RoleAssignmentRequestPolicyValidationFailed` : la durée demandée dépasse ce qu'autorisent les paramètres du rôle (étape 3). Gardez `P90D` ou moins.

**Q4** – Yannick a-t-il, à cet instant, le droit de créer un utilisateur ? Pourquoi les paramètres imposent-ils une fin aux attributions éligibles ?

### Étape 5 – Yannick active son rôle (10 min)

```powershell
Nouveau-Tap $Yannick.UserPrincipalName
```

1. Fenêtre **InPrivate** > <https://entra.microsoft.com> > connexion en Yannick (UPN `y.morvan@brumeaNN.<domaine-du-lab>`, TAP).
2. Essayez d'abord : **Identité** > **Utilisateurs** > **Tous les utilisateurs** : **+ Nouvel utilisateur** est grisé.
3. **Identité** > **Gouvernance des identités** > **Privileged Identity Management** > **Mes rôles** > **Rôles Microsoft Entra** > onglet **Rôles éligibles** : deux lignes.
4. Ligne **Administrateur d'utilisateurs** > **Activer**. **Durée** : **2** heures (le maximum : le rôle doit tenir pendant le déjeuner). **Raison** : `Création des comptes du cabinet de Saint-Malo`. **Activer**.
5. Si une MFA est redemandée, utilisez le même TAP. La page affiche les étapes (**Traitement de la demande**, **Activation du rôle**, **Validation de l'activation**), puis se recharge.
6. Onglet **Rôles actifs** : **Administrateur d'utilisateurs**, **Heure de fin** dans 2 heures.

Laissez la fenêtre InPrivate ouverte pendant le déjeuner.

```powershell
Get-MgRoleManagementDirectoryRoleAssignmentScheduleInstance -All -Filter "principalId eq '$($Yannick.Id)'" -ExpandProperty RoleDefinition |
    Select-Object @{ n = "Role"; e = { $_.RoleDefinition.DisplayName } }, AssignmentType, EndDateTime
```

**Résultat attendu** : `User Administrator  Activated  <dans 2 h, en UTC>`.

**Q5** – Que se passe-t-il techniquement à l'activation ? Pourquoi Yannick doit-il parfois recharger la page ou se reconnecter avant de pouvoir utiliser son rôle ?

> **12h30, déjeuner.** Au retour, si la session PowerShell a été fermée : point de départ (variables, `Connect-MgGraph`, `Nouveau-Tap`, `$Yannick`, `$Ines`, `$Stagiaire`).

### Étape 6 – Utiliser, auditer, désactiver (7 min)

Dans la fenêtre InPrivate de Yannick (rechargez la page ; si la session a expiré, reconnectez-vous avec le même TAP) :

1. **Identité** > **Utilisateurs** > **Tous les utilisateurs** : **+ Nouvel utilisateur** est maintenant actif. Ne créez rien.
2. **Protection** > **Accès conditionnel** > **Stratégies** : **+ Nouvelle stratégie** est toujours grisé (rôle Administrateur de l'accès conditionnel non activé).
3. **Privileged Identity Management** > **Mes rôles** > **Rôles actifs** > **Administrateur d'utilisateurs** > **Désactiver** > **Désactiver**.

Fermez la fenêtre InPrivate. Dans votre session `admin` : **Privileged Identity Management** > **Rôles Microsoft Entra** > **Audit des ressources** : les lignes de l'activation et de la désactivation, avec la justification.

**Q6** – Quelles informations l'audit donne-t-il sur l'activation ? Pourquoi désactiver soi-même plutôt qu'attendre la fin des 2 heures ?

### Étape 7 – Alertes, et une conversion en éligible (7 min)

**Rôles Microsoft Entra** > **Alertes** > **Analyser** (le calcul prend une minute). Ouvrez chaque alerte : description, attributions concernées, correction proposée. Attendez-vous à **Des rôles sont attribués en dehors de Privileged Identity Management** (les attributions faites par `New-MgRoleManagementDirectoryRoleAssignment` au TP 09), et selon les seuils à **Il y a trop d'administrateurs généraux**.

Convertissez l'attribution **active permanente** du stagiaire (Administrateur du support technique) en attribution **éligible** :

```powershell
$Helpdesk = "729827e3-9c14-49f7-bb1b-9608f156bbb8"    # Administrateur du support technique
New-MgRoleManagementDirectoryRoleEligibilityScheduleRequest -BodyParameter @{
    action = "adminAssign"; justification = "Conversion en éligible (alerte PIM)"
    principalId = $Stagiaire.Id; roleDefinitionId = $Helpdesk; directoryScopeId = "/"
    scheduleInfo = @{ startDateTime = (Get-Date).ToUniversalTime().ToString("o"); expiration = @{ type = "afterDuration"; duration = "P180D" } }
} | Select-Object Action, Status
Get-MgRoleManagementDirectoryRoleAssignment -Filter "roleDefinitionId eq '$Helpdesk' and principalId eq '$($Stagiaire.Id)'" |
    ForEach-Object { Remove-MgRoleManagementDirectoryRoleAssignment -UnifiedRoleAssignmentId $_.Id }
```

**Résultat attendu** : `adminAssign  Provisioned`, puis rien (la suppression ne renvoie rien). Le stagiaire devra activer son rôle chaque matin (sans approbation : les paramètres d'Administrateur du support technique sont restés par défaut).

**Q7** – Les deux comptes de secours restent administrateurs généraux **actifs permanents**. L'alerte vous le reproche peut-être : pourquoi est-ce voulu ?

### Étape 8 – Une révision d'accès (démonstration guidée) (8 min)

Les huit recrues de `SG-Comptables` ont accès au SAML Toolkit et à Brumea Dossiers. À la fin de la saison fiscale, Gwenaëlle doit confirmer qui en a encore besoin.

1. **Identité** > **Gouvernance des identités** > **Révisions d'accès** > **+ Nouvelle révision d'accès**.
2. **Sélectionner ce qu'il faut réviser** : **Équipes + Groupes** ; **Étendue de la révision** : **Sélectionner des équipes + groupes** > `SG-Comptables` ; **Étendue** : **Tous les utilisateurs** > **Suivant : Révisions**.
3. **Sélectionner les réviseurs** : **Utilisateurs ou groupes sélectionnés** > `Gwenaëlle Le Bihan`. **Durée (en jours)** : `3` ; **Récurrence de la révision** : **Une seule fois** > **Suivant : Paramètres**.
4. **Appliquer automatiquement les résultats à la ressource** : coché ; **Si les réviseurs ne répondent pas** : **Aucune modification** ; **Recommandations du réviseur** : coché > **Suivant : Vérifier + créer**.
5. **Nom de la révision** : `Revision-SG-Comptables-fin-de-saison` > **Créer**.

L'état passe de **Initialisation** à **Actif** en une à deux minutes. Ouvrez la révision : **Résultats** liste les huit recrues, **Non révisé**.

**Q8** – Que se passe-t-il pour une recrue que Gwenaëlle refuse ? Et pour celles qu'elle oublie de traiter ? Où Gwenaëlle fait-elle sa révision ?

### Étape 9 – Le script `attributions-pim.ps1` (8 min)

```powershell
Copy-Item tp\11-pim\attributions-pim.ps1 scripts\
notepad scripts\attributions-pim.ps1
```

Complétez les deux `TODO` :

| TODO | À écrire |
|------|----------|
| 1 | Lire les attributions éligibles : `Get-MgRoleManagementDirectoryRoleEligibilitySchedule -All -ExpandProperty Principal` |
| 2 | Pour une attribution active, l'état : `Activé (PIM)` si `AssignmentType` vaut `Activated`, `Actif permanent` si `EndDateTime` est vide, sinon `Actif (temporaire)` |

```powershell
.\scripts\attributions-pim.ps1
```

**Résultat attendu** : un tableau trié par rôle avec la colonne **Etat** : `Éligible` (Yannick : `User Administrator`, `Conditional Access Administrator` ; stagiaire.it : `Helpdesk Administrator`), `Actif permanent` (admin, secours01, secours02, Inès, Sophie, le rôle personnalisé du stagiaire…), puis le décompte par état.

## Questions de fin

9. PIM gère aussi des **groupes** (bonus) et des **ressources Azure**. Donnez un exemple d'usage de chacun chez Brumea.
10. Le compte `admin` avec lequel vous travaillez est toujours administrateur général actif permanent. Comment le convertir sans vous enfermer dehors ?
11. Relisez l'incident : avec PIM, qu'aurait obtenu l'attaquant qui a hameçonné le compte du prestataire ?

## Fin du TP

Ne supprimez rien : le TP 13 rendra le responsable du cabinet de Saint-Malo éligible sur son unité administrative. La révision d'accès peut rester active (elle se termine seule dans 3 jours, sans rien modifier si personne ne répond).

```powershell
.\scripts\attributions-pim.ps1
```

## Bonus

- **PIM pour les groupes** : **Privileged Identity Management** > **Groupes** > **Découvrir les groupes** > `SG-Dossiers-Lecteurs` > **Gérer les groupes**. Rendez Inès Haddad **membre éligible** de `SG-Dossiers-Lecteurs` : elle activera son accès à Brumea Dossiers quand elle en aura besoin.
- **Approbation** : rendez Yannick éligible à **Administrateur général** pour 1 jour, faites-lui demander l'activation, puis approuvez en Inès (InPrivate, `Nouveau-Tap $Ines.UserPrincipalName` > **Privileged Identity Management** > **Approuver les demandes**). Supprimez ensuite l'attribution éligible.
- Relancez la révision en **Trimestrielle**, avec pour réviseurs **Gestionnaires des utilisateurs** : que faudrait-il renseigner dans l'annuaire pour que cela fonctionne ?
