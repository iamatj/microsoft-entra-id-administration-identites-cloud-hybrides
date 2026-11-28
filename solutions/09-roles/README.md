# Correction du TP 09 – Rôles et délégation

Fichier corrigé : `solutions/09-roles/scripts/inventaire-roles.ps1` (à copier dans `scripts/`).

## Déroulé attendu

| Étape | Durée | État à la fin |
|-------|-------|---------------|
| 1 | 5 min | 4 administrateurs généraux identifiés |
| 2 | 9 min | `stagiaire.it` : Administrateur du support technique, plus administrateur général ; testé |
| 3 | 6 min | `Reader` Azure du stagiaire sur `rg-brumea-identites` |
| 4 | 11 min | `UA-Cabinet-Vannes` dynamique (5 membres), Sophie Administrateur d'utilisateurs de l'UA ; testé |
| 5 | 6 min | `Brumea - Lecteur des applications` attribué au stagiaire |
| 6 | 2 min | Inès : Lecteur général |
| 7 | 6 min | `scripts/inventaire-roles.ps1` fonctionne |

Équivalents PowerShell des gestes faits dans le portail :

```powershell
# Étape 2 : retirer Administrateur général, attribuer Administrateur du support technique
Get-MgRoleManagementDirectoryRoleAssignment -Filter "roleDefinitionId eq '$GA' and principalId eq '$($Stagiaire.Id)'" |
    ForEach-Object { Remove-MgRoleManagementDirectoryRoleAssignment -UnifiedRoleAssignmentId $_.Id }
New-MgRoleManagementDirectoryRoleAssignment -PrincipalId $Stagiaire.Id -DirectoryScopeId "/" `
    -RoleDefinitionId "729827e3-9c14-49f7-bb1b-9608f156bbb8"            # Administrateur du support technique

# Étape 4 : l'UA dynamique et la délégation
$UaVannes = New-MgDirectoryAdministrativeUnit -BodyParameter @{
    displayName = "UA-Cabinet-Vannes"; description = "Salariés du cabinet de Vannes"
    membershipType = "Dynamic"; membershipRule = '(user.physicalDeliveryOfficeName -eq "Vannes")'
    membershipRuleProcessingState = "On" }
$Sophie = Get-MgUser -Filter "displayName eq 'Sophie Daniel'"
New-MgRoleManagementDirectoryRoleAssignment -PrincipalId $Sophie.Id -DirectoryScopeId "/administrativeUnits/$($UaVannes.Id)" `
    -RoleDefinitionId "fe930be7-5e62-47db-91af-98c3a49a38b1"            # Administrateur d'utilisateurs
```

## Réponses

**Q1.** Moins de cinq (recommandation Microsoft), et au moins deux pour ne jamais dépendre d'une seule personne. Justifiables : `secours01` et `secours02` (comptes de secours, TP 07), et, sur le lab, `admin` (le compte de travail ; voir question 9). `stagiaire.it` ne l'est pas : son métier, réinitialiser des mots de passe, demande un rôle bien plus petit. Dans PIM (TP 11), l'alerte « Il y a trop d'administrateurs généraux » se déclenche à partir de 5 par défaut.

**Q2.** Le rôle **Administrateur du support technique** peut réinitialiser le mot de passe des utilisateurs **sans rôle** d'administration et de certains rôles moins privilégiés (Lecteur des rapports, Lecteur général, autres administrateurs du support technique…). Il ne peut pas toucher un administrateur général : sinon, il pourrait réinitialiser son mot de passe et devenir administrateur général à sa place (élévation de privilèges). La matrice « qui peut réinitialiser le mot de passe de qui » est dans la documentation Microsoft des rôles intégrés.

**Q3.** Non, par défaut. Être administrateur général donne tout pouvoir sur **l'annuaire** (utilisateurs, groupes, applications, stratégies), pas sur les **ressources Azure**. Il pouvait toutefois s'en donner le droit : le bouton **Gestion de l'accès pour les ressources Azure** (Propriétés du tenant) lui attribue **Administrateur de l'accès utilisateur** sur toutes les souscriptions (bonus). Différences :

| | Rôle Microsoft Entra | Rôle Azure (RBAC) |
|--|----------------------|-------------------|
| Où il est défini | dans le tenant (Entra ID) | dans Azure Resource Manager |
| Ce qu'il protège | objets de l'annuaire, services Microsoft 365 | groupes d'administration, abonnements, groupes de ressources, ressources |
| Portée | tenant, unité administrative, application | `/`, groupe d'administration, abonnement, groupe de ressources, ressource |
| Exemples | Administrateur général, Administrateur d'utilisateurs | Propriétaire, Contributeur, Lecteur |
| Outil | portail Entra, `Microsoft.Graph` | portail Azure, `az role assignment`, `Az` |

**Q4.** Loïc Jaouen est **synchronisé** depuis l'AD : son mot de passe appartient à l'AD. Le réinitialiser dans le cloud n'est possible qu'avec l'**écriture différée des mots de passe**, non configurée (même cause qu'au TP 08). Sophie a donc les droits, mais l'opération ne peut pas aboutir ; pour les comptes synchronisés, la délégation équivalente se fait dans l'AD (délégation de contrôle sur `OU=Vannes`, TP 03). **Unité administrative de gestion restreinte** : **Oui** protège les membres de l'UA contre les administrateurs à portée tenant (un Administrateur d'utilisateurs ou du support technique du siège ne peut plus les modifier) : seuls les administrateurs attribués **sur l'UA** agissent ; même un administrateur général à portée tenant doit d'abord s'attribuer un rôle sur l'UA. On s'en sert pour des comptes sensibles (direction, paie). Le choix se fait à la création ; il ne se modifie pas ensuite.

**Q5.** Une licence **Microsoft Entra ID P1** (ou P2) pour créer et attribuer un rôle personnalisé. Non pour l'exemple demandé : les rôles personnalisés ne couvrent qu'une partie des autorisations (applications, utilisateurs, groupes, appareils et quelques autres) ; les stratégies d'accès conditionnel (`microsoft.directory/conditionalAccessPolicies/…`) ne font pas partie des autorisations disponibles pour un rôle personnalisé. On utilise **Administrateur de l'accès conditionnel**, avec PIM.

**Q6.** La RSSI a besoin de **tout voir** (paramètres, stratégies, rapports, journaux, rôles) pour répondre à l'assureur et mener des audits, sans pouvoir rien modifier par erreur ni être une cible qui donne les clés du tenant. **Lecteur général** est la version « lecture seule » d'Administrateur général. **Administrateur de la sécurité** peut modifier les stratégies d'Identity Protection, de Defender, etc. ; on le lui donnera en **éligible** dans PIM pour les jours où elle doit agir.

**Q7.** Non. Il ne montre que les attributions **actives** de rôles **Microsoft Entra**. Lui échappent : les attributions **éligibles** de PIM (TP 11) ; les rôles **Azure** (RBAC, étape 3) ; les **propriétaires** d'applications et de principaux de service (qui peuvent ajouter des secrets) ; les **autorisations d'application** accordées à des applications (par exemple `RoleManagement.ReadWrite.Directory`, qui permet de se donner n'importe quel rôle) ; les droits d'administration dans les services (Exchange, SharePoint, Intune) et dans l'AD local (`Admins du domaine`, qui contrôle aussi les comptes synchronisés). Le compte `Sync_SRV01_…` n'apparaît pas si votre version d'Entra Connect s'authentifie par une application.

Résultat type (raccourci) :

```text
Role                               Principal                          Type             Portee            Integre
----                               ---------                          ----             ------            -------
Brumea - Lecteur des applications  stagiaire.it@brumea01.onmicrosoft… user             Tenant            False
Directory Synchronization Accounts Sync_SRV01_3f2a…@brumea01.onmicr… user             Tenant            True
Global Administrator               admin@brumea01.onmicrosoft.com     user             Tenant            True
Global Administrator               secours01@brumea01.onmicrosoft.com user             Tenant            True
Global Administrator               secours02@brumea01.onmicrosoft.com user             Tenant            True
Global Reader                      i.haddad@brumea01.<domaine>        user             Tenant            True
Helpdesk Administrator             stagiaire.it@brumea01.onmicrosoft… user             Tenant            True
User Administrator                 s.daniel@brumea01.<domaine>        user             UA-Cabinet-Vannes True
Administrateurs généraux : 3
```

**8.** Un compte d'administrateur général utilisé tous les jours, par une personne peu expérimentée, sur un poste ordinaire : une seule session volée (hameçonnage, jeton dérobé sur un poste infecté) donne le tenant entier. Le stagiaire pouvait aussi, par erreur, supprimer des utilisateurs, désactiver l'accès conditionnel, accorder un consentement à une application malveillante, inviter n'importe qui. Enfin, à son départ, un compte oublié reste administrateur général. Le moindre privilège limite le rayon d'explosion de chacune de ces erreurs.

**9.** En production : un compte d'administration **dédié** par administrateur (distinct de son compte de messagerie), cloud uniquement, avec une MFA résistante à l'hameçonnage (FIDO2, Windows Hello), utilisé depuis un poste d'administration ; et le rôle **Administrateur général** en **éligible** dans PIM, activé pour une durée courte avec justification (TP 11). Seuls les comptes de secours restent administrateurs généraux permanents.

**10.** Retirer : **Unités administratives** > `UA-Cabinet-Vannes` > **Rôles et administrateurs** > **Administrateur d'utilisateurs** > supprimer l'attribution de Sophie (ou `Remove-MgRoleManagementDirectoryRoleAssignment`). Donner pour trois mois : avec PIM (TP 11), une attribution **éligible** (ou active) **avec une date de fin**, à la portée de l'UA ; elle expire toute seule, sans que personne n'ait à penser à la retirer.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| Le stagiaire voit encore tout après le retrait | jeton encore valable | se déconnecter, ou `Revoke-MgUserSignInSession` |
| `Nouveau-Tap` : « The term … is not recognized » | fonction non définie dans la session (nouvelle fenêtre) | recoller la fonction du point de départ |
| Connexion du stagiaire refusée par `CA001` | la MFA est exigée pour les rôles d'administration | c'est voulu ; le TAP la satisfait |
| `az role assignment create` : `AuthorizationFailed` | `admin` n'est pas Propriétaire de l'abonnement | demander au formateur, ou se l'attribuer depuis un compte Propriétaire |
| `az login` : « No subscriptions found » | mauvais tenant, ou abonnement non rattaché | `az login --tenant $Tenant`, `az account list -o table` |
| UA vide | calcul dynamique en cours, ou attribut `Bureau` vide | attendre ; `Get-MgUser -All -Property DisplayName,OfficeLocation` |
| Sophie : « Vous n'avez pas accès » sur Inès Le Roux depuis **Tous les utilisateurs** | le portail n'applique la délégation que depuis l'UA sur certains écrans | passer par **Unités administratives** > `UA-Cabinet-Vannes` > **Utilisateurs** |
| `New-MgRoleManagementDirectoryRoleDefinition` : `400` sur une autorisation | autorisation non disponible pour les rôles personnalisés | garder les deux autorisations `…/allProperties/read` |
| Le script s'arrête sur `TODO 1` | squelette non complété | voir la correction |
