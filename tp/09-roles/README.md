# TP 09 – Rôles et délégation

| Durée | Branche | Correction |
|-------|---------|------------|
| 45 min (16h00 – 16h45) | `tp-09-roles` | `solutions/09-roles/` (`README.md` et `scripts/`) |

## L'incident

> Mercredi, 15h50. L'assureur cyber envoie son questionnaire : « Combien de comptes disposent de droits d'administration globale sur votre annuaire ? Justifiez chacun. » Inès compte. Parmi eux, `stagiaire.it`, le compte du stagiaire de l'informatique, administrateur général depuis septembre « pour aller plus vite » : il réinitialise trois mots de passe par jour. À Vannes, Sophie Daniel, responsable de cabinet, aimerait gérer elle-même ses salariés plutôt que d'appeler Rennes.

## Objectifs

- Inventorier les rôles d'administration du tenant.
- Appliquer le moindre privilège : le bon rôle intégré, à la bonne portée.
- Distinguer les **rôles Microsoft Entra** (l'annuaire) du **RBAC Azure** (les ressources Azure).
- Déléguer sur une partie de l'annuaire avec une **unité administrative**.
- Créer un **rôle personnalisé**.

## Point de départ

Sur SRV01, dans PowerShell 7 (`pwsh`) :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-09-roles
$NN      = "01"
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "User.Read.All", "RoleManagement.ReadWrite.Directory", `
    "AdministrativeUnit.ReadWrite.All", "UserAuthenticationMethod.ReadWrite.All", "Directory.Read.All"
$GA = "62e90394-69f5-4237-9190-012177145e10"     # Administrateur général (Global Administrator)
```

`tp/09-roles/inventaire-roles.ps1` est le squelette de l'étape 7.

Pour se connecter avec un compte de test sans lui inscrire de MFA, ce TP utilise un **Passe d'accès temporaire** (TAP, TP 06) d'une heure. Définissez une fois cette petite fonction :

```powershell
function Nouveau-Tap([string] $Upn) {
    $t = New-MgUserAuthenticationTemporaryAccessPassMethod -UserId $Upn -BodyParameter @{ lifetimeInMinutes = 60; isUsableOnce = $false }
    "$Upn  TAP : $($t.TemporaryAccessPass)"
}
```

> Si `Nouveau-Tap` répond que la méthode n'est pas activée pour l'utilisateur : **Protection** > **Méthodes d'authentification** > **Stratégies** > **Passe d'accès temporaire** > cibler **Tous les utilisateurs** (voir TP 08).

## Étapes

### Étape 1 – Qui est administrateur général ? (5 min)

```powershell
Get-MgRoleManagementDirectoryRoleAssignment -All -Filter "roleDefinitionId eq '$GA'" -ExpandProperty Principal |
    ForEach-Object { $_.Principal.AdditionalProperties.userPrincipalName }
```

**Résultat attendu** : quatre comptes : `admin@…`, `stagiaire.it@…`, `secours01@…`, `secours02@…` (dans un ordre quelconque).

Dans le portail : **Identité** > **Rôles et administrateurs** > **Rôles et administrateurs**. Tapez « Administrateur général » dans la zone de recherche, ouvrez le rôle, puis **Attributions** : les mêmes quatre comptes, onglet **Attributions actives**. Revenez à la liste et cliquez sur **Description** d'un rôle pour voir ses autorisations.

**Q1** – Combien d'administrateurs généraux Microsoft recommande-t-il au maximum ? Lesquels des quatre sont justifiables devant l'assureur ?

### Étape 2 – Le stagiaire : Administrateur du support technique (9 min)

1. **Rôles et administrateurs** > **Administrateur général** > **Attributions** > **Attributions actives** > ligne `Stagiaire Informatique` > **Supprimer** > **Oui**.
2. Revenez à **Rôles et administrateurs**, ouvrez **Administrateur du support technique** > **+ Ajouter des attributions**.
3. **Sélectionner un ou plusieurs membres** > `Stagiaire Informatique` > **Sélectionner** > **Suivant**.
4. **Type d'attribution** : **Actif** ; cochez **Attribué de façon permanente** ; justification : `Réinitialisation des mots de passe des salariés` > **Attribuer**.

> Avec une licence P2, l'assistant d'attribution est celui de PIM (éligible / actif). Nous restons en **actif permanent** aujourd'hui ; le TP 11 reviendra sur ce choix.

```powershell
$Stagiaire = Get-MgUser -UserId "stagiaire.it@$Tenant"
Get-MgRoleManagementDirectoryRoleAssignment -All -Filter "principalId eq '$($Stagiaire.Id)'" -ExpandProperty RoleDefinition |
    ForEach-Object { $_.RoleDefinition.DisplayName }
Nouveau-Tap "stagiaire.it@$Tenant"
```

**Résultat attendu** : `Helpdesk Administrator` (le nom de l'API est en anglais), puis le TAP du stagiaire.

**Testez** : fenêtre InPrivate, <https://entra.microsoft.com>, connexion en `stagiaire.it@…` avec le TAP (cliquez sur **Utiliser un mot de passe à la place** si la page demande un mot de passe, puis choisissez le passe d'accès temporaire). Si la page **Protéger votre compte** s'affiche, cliquez sur **Ignorer pour l'instant**.

1. **Identité** > **Utilisateurs** > **Tous les utilisateurs** > `Yanis Bellec` (une recrue) > **Réinitialiser le mot de passe** : le bouton fonctionne. Fermez le volet sans valider.
2. Même chose sur `Compte de secours 01` : refusé (bouton grisé ou message d'autorisation insuffisante).
3. **Protection** > **Accès conditionnel** > **Stratégies** : la liste s'affiche, mais **+ Nouvelle stratégie** est grisé.

Fermez la fenêtre InPrivate.

> Le changement de rôle prend effet au prochain jeton : si le stagiaire était déjà connecté, il garde ses droits d'administrateur général jusqu'à sa reconnexion (jusqu'à une heure). Pour un retrait urgent, révoquez aussi ses sessions : `Revoke-MgUserSignInSession -UserId $Stagiaire.Id`.

**Q2** – Pourquoi le support technique peut-il réinitialiser le mot de passe d'une recrue mais pas celui d'un compte de secours ?

### Étape 3 – Comparer avec le RBAC Azure (6 min)

Les rôles Microsoft Entra portent sur l'annuaire. Les ressources Azure (abonnement, groupes de ressources, machines) ont leur propre système : le RBAC Azure.

```powershell
az login --tenant $Tenant                     # compte admin@…, avec l'abonnement du lab cette fois
$Sub = az account show --query id --output tsv
az role assignment create --assignee "stagiaire.it@$Tenant" --role Reader --scope "/subscriptions/$Sub/resourceGroups/rg-brumea-identites" --output table
az role assignment list --assignee "stagiaire.it@$Tenant" --all --output table
```

**Résultat attendu** : une attribution `Reader` sur la portée `/subscriptions/…/resourceGroups/rg-brumea-identites`.

> Si `az role assignment create` répond `AuthorizationFailed`, votre compte `admin` n'a pas de rôle **Propriétaire** ou **Administrateur de l'accès utilisateur** sur l'abonnement : être administrateur général ne suffit pas (voir Q3).

**Q3** – Le stagiaire était administrateur général : avait-il accès aux machines virtuelles Azure de Brumea ? Citez deux différences entre un rôle Entra et un rôle Azure (où il est défini, sur quelle portée).

### Étape 4 – L'unité administrative du cabinet de Vannes (11 min)

Les comptes AD ont l'attribut **Bureau** (`physicalDeliveryOfficeName`) rempli avec le cabinet, synchronisé dans Entra ID ; le script des recrues (TP 02) remplit le même champ (`OfficeLocation`).

```powershell
Get-MgUser -All -Property DisplayName, OfficeLocation | Where-Object OfficeLocation -eq "Vannes" | Select-Object DisplayName
```

**Résultat attendu** : Sophie Daniel, Loïc Jaouen, Inès Le Roux, Lucas Prigent, Chloé Nédélec.

1. **Identité** > **Rôles et administrateurs** > **Unités administratives** > **+ Ajouter**.
2. **Nom** : `UA-Cabinet-Vannes` ; **Description** : `Salariés du cabinet de Vannes` ; laissez **Unité administrative de gestion restreinte** sur **Non** > **Suivant : Attribuer des rôles**.
3. Cliquez sur **Administrateur d'utilisateurs** > **+ Ajouter des attributions** > `Sophie Daniel` > **Sélectionner** (si l'assistant PIM s'ouvre : **Actif**, **Attribué de façon permanente**, justification `Responsable du cabinet de Vannes`).
4. **Vérifier + créer** > **Créer**.
5. Ouvrez `UA-Cabinet-Vannes` > **Propriétés** > **Type d'appartenance** : **Utilisateur dynamique** > **Ajouter une requête dynamique** > **Modifier** (éditeur de syntaxe), et collez :

   ```text
   (user.physicalDeliveryOfficeName -eq "Vannes")
   ```

   **Enregistrer** > **Enregistrer**.

```powershell
$UaVannes = Get-MgDirectoryAdministrativeUnit -Filter "displayName eq 'UA-Cabinet-Vannes'"
$UaVannes | Select-Object DisplayName, MembershipType, MembershipRule
Get-MgDirectoryAdministrativeUnitMember -AdministrativeUnitId $UaVannes.Id -All |
    ForEach-Object { $_.AdditionalProperties.displayName }
Nouveau-Tap (Get-MgUser -Filter "displayName eq 'Sophie Daniel'").UserPrincipalName
```

**Résultat attendu** : `MembershipType` = `Dynamic`, puis les cinq salariés de Vannes, puis le TAP de Sophie.

> Le calcul des membres dynamiques prend de quelques secondes à quelques minutes. Si la liste est vide, relancez la commande `Get-MgDirectoryAdministrativeUnitMember` une minute plus tard.

**Testez** en InPrivate, connecté en Sophie (UPN `s.daniel@brumeaNN.<domaine-du-lab>`, TAP) sur <https://entra.microsoft.com> :

1. **Identité** > **Rôles et administrateurs** > **Unités administratives** > `UA-Cabinet-Vannes` > **Utilisateurs** > `Inès Le Roux` > **Réinitialiser le mot de passe** > **Réinitialiser le mot de passe** : un mot de passe temporaire s'affiche (inutile de le noter).
2. **Identité** > **Utilisateurs** > **Tous les utilisateurs** > `Hugo Le Gall` (Rennes) > **Réinitialiser le mot de passe** : refusé.
3. Dans l'UA, ouvrez `Loïc Jaouen` > **Réinitialiser le mot de passe** : notez le message.

Fermez la fenêtre InPrivate.

**Q4** – Pourquoi Sophie ne peut-elle pas réinitialiser le mot de passe de Loïc Jaouen, pourtant dans son UA ? Que changerait **Unité administrative de gestion restreinte** : **Oui** ?

### Étape 5 – Un rôle personnalisé (6 min)

Le stagiaire doit aussi tenir l'inventaire des applications (TP 10) sans pouvoir les modifier. Aucun rôle intégré ne fait exactement cela : **Lecteur général** voit tout l'annuaire, **Administrateur d'applications** modifie.

```powershell
$def = @{
    displayName     = "Brumea - Lecteur des applications"
    description     = "Lit les inscriptions d'applications et les applications d'entreprise, sans rien modifier."
    isEnabled       = $true
    rolePermissions = @(@{ allowedResourceActions = @(
        "microsoft.directory/applications/allProperties/read",
        "microsoft.directory/servicePrincipals/allProperties/read") })
}
$Role = New-MgRoleManagementDirectoryRoleDefinition -BodyParameter $def
New-MgRoleManagementDirectoryRoleAssignment -PrincipalId $Stagiaire.Id -RoleDefinitionId $Role.Id -DirectoryScopeId "/" |
    Select-Object RoleDefinitionId, DirectoryScopeId
```

**Résultat attendu** : l'identifiant du nouveau rôle et la portée `/`.

Dans le portail : **Rôles et administrateurs**, filtre **Type** : **Personnalisé** : `Brumea - Lecteur des applications` > **Description** > **Autorisations** : les deux autorisations. **Attributions** : `Stagiaire Informatique`.

**Q5** – Quelle licence faut-il pour un rôle personnalisé ? Pourriez-vous créer un rôle personnalisé « peut modifier les stratégies d'accès conditionnel mais pas les supprimer » ?

### Étape 6 – Inès : Lecteur général (2 min)

```powershell
$Ines = Get-MgUser -Filter "displayName eq 'Inès Haddad'"
New-MgRoleManagementDirectoryRoleAssignment -PrincipalId $Ines.Id -DirectoryScopeId "/" `
    -RoleDefinitionId "f2ef992c-3afb-46b9-b7cf-a126ee74c451" | Select-Object RoleDefinitionId     # Lecteur général
```

**Résultat attendu** : `f2ef992c-3afb-46b9-b7cf-a126ee74c451`.

**Q6** – Pourquoi **Lecteur général** pour la RSSI, plutôt que **Administrateur de la sécurité** ou **Administrateur général** ?

### Étape 7 – Le script `inventaire-roles.ps1` (6 min)

```powershell
Copy-Item tp\09-roles\inventaire-roles.ps1 scripts\
notepad scripts\inventaire-roles.ps1
```

Complétez les deux `TODO` :

| TODO | À écrire |
|------|----------|
| 1 | La portée lisible : `Tenant` si `DirectoryScopeId` vaut `/`, sinon le nom de l'unité administrative (table `$unites` fournie), sinon la valeur brute |
| 2 | Compter les attributions du rôle Administrateur général (`$GA`) et afficher un avertissement en jaune s'il y en a plus de 4 |

```powershell
.\scripts\inventaire-roles.ps1
```

**Résultat attendu** : un tableau trié par rôle. Les rôles intégrés portent leur nom anglais, celui que renvoie l'API : `Global Administrator` (3 lignes : admin, secours01, secours02), `Helpdesk Administrator` et `Brumea - Lecteur des applications` (stagiaire.it), `User Administrator` portée `UA-Cabinet-Vannes` (Sophie Daniel), `Global Reader` (Inès Haddad), `Directory Synchronization Accounts` (compte `Sync_SRV01_…`), puis la ligne `Administrateurs généraux : 3`.

**Q7** – Le script montre-t-il **tous** les droits d'administration du tenant ? Qu'est-ce qui pourrait lui échapper ?

## Questions de fin

8. Relisez l'incident. Quels risques concrets faisait courir le stagiaire administrateur général, au-delà de sa bonne foi ?
9. Le compte `admin@brumeaNN.onmicrosoft.com` avec lequel vous travaillez est administrateur général permanent. Que faudrait-il en faire en production ?
10. Sophie part en congé maternité. Comment lui retirer sa délégation, et comment la donner à son adjoint pour trois mois seulement ?

## Fin du TP

Ne supprimez rien : `UA-Cabinet-Vannes`, le rôle personnalisé et les attributions servent au TP 11 (PIM) et au TP 13 (atelier). L'attribution `Reader` du stagiaire sur `rg-brumea-identites` peut rester.

```powershell
Get-MgRoleManagementDirectoryRoleAssignment -All -Filter "roleDefinitionId eq '$GA'" | Measure-Object | Select-Object Count
```

**Résultat attendu** : `Count` = `3`.

## Bonus

- Créez `UA-Cabinet-Lorient` sur le même modèle et rendez Kévin Le Floch **Administrateur du support technique** de cette UA, cette fois entièrement en PowerShell (`New-MgDirectoryAdministrativeUnit` avec `membershipType = "Dynamic"`, puis `New-MgRoleManagementDirectoryRoleAssignment -DirectoryScopeId "/administrativeUnits/<id>"`).
- **Propriétés** du tenant (**Identité** > **Vue d'ensemble** > **Propriétés**) : trouvez **Gestion de l'accès pour les ressources Azure**. Que se passe-t-il si un administrateur général passe ce bouton à **Oui** ? Ne le faites pas, ou remettez-le à **Non** aussitôt.
- Ouvrez `Brumea - Lecteur des applications` > **Description** > **Autorisations** et comparez avec celles d'**Administrateur d'applications cloud** : combien d'autorisations de plus ?
