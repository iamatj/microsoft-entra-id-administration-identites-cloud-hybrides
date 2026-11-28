# Correction du TP 11 – Privileged Identity Management

Fichier corrigé : `solutions/11-pim/scripts/attributions-pim.ps1` (à copier dans `scripts/`).

## Déroulé attendu

| Étape | Durée | État à la fin |
|-------|-------|---------------|
| 1 | 4 min | PIM ouvert, vocabulaire posé |
| 2 | 6 min | inventaire : tout est actif permanent |
| 3 | 10 min | 3 rôles réglés (2 h, MFA, justification ; approbation d'Inès pour Administrateur général) |
| 4 | 10 min | Yannick éligible à Administrateur d'utilisateurs (portail) et de l'accès conditionnel (Graph) |
| 5 | 10 min | Yannick a activé Administrateur d'utilisateurs pour 2 h |
| déjeuner | | le rôle reste actif |
| 6 | 7 min | rôle utilisé, désactivé, audit lu |
| 7 | 7 min | alertes analysées ; stagiaire.it éligible (plus actif) au support technique |
| 8 | 8 min | révision `Revision-SG-Comptables-fin-de-saison` active |
| 9 | 8 min | `scripts/attributions-pim.ps1` fonctionne |

## Réponses

**Q1.** **Éligible** : la personne **peut** obtenir le rôle, mais ne l'a pas ; elle doit l'**activer** (avec MFA, justification, approbation éventuelle) pour une durée limitée. **Actif** : la personne a le rôle, ses jetons le portent. **Actif permanent** : sans date de fin, pour toujours (la situation de départ du tenant). **Actif jusqu'au …** : actif sans activation, mais seulement jusqu'à une date (un prestataire pour la durée de sa mission). L'activation d'un rôle éligible produit une attribution active temporaire, de type **Activé**.

**Q2.** Restent **actives permanentes** : `secours01` et `secours02` (le jour où PIM, la MFA ou les approbateurs ne répondent plus, ils doivent marcher sans dépendre de rien) ; le compte de synchronisation (`Directory Synchronization Accounts`, un compte technique qui ne peut pas activer). **À convertir en éligibles** : `admin` (en production, voir question 10), le support technique du stagiaire (étape 7), Lecteur général d'Inès et la délégation de Sophie sur l'UA (moins urgents : rôles en lecture ou à portée limitée, mais même principe), le rôle personnalisé du stagiaire. Règle simple : tout rôle privilégié est éligible, sauf les comptes de secours.

**Q3.** `CA001` exige la MFA **à la connexion**, et seulement si l'utilisateur a déjà le rôle actif. Une session ouverte le matin avec MFA reste valide des heures ; un jeton volé aussi. La MFA **à l'activation** prouve que c'est bien la personne, **au moment** où elle demande le privilège, même dans une session ancienne ; avec un **contexte d'authentification**, on peut même exiger une MFA résistante à l'hameçonnage à cet instant précis. L'approbation ralentit (il faut qu'Inès réponde) : on la réserve au rôle qui donne tout, Administrateur général, rarement nécessaire au quotidien. Administrateur d'utilisateurs est activé souvent : l'approbation y deviendrait un tampon automatique.

**Q4.** Non. Être éligible ne donne aucun droit : il faut d'abord activer. Une éligibilité sans fin finit par être oubliée (la personne change de poste, quitte l'informatique) : la fin oblige à re-justifier (prolongation demandée par la personne, approuvée par un administrateur) et nettoie toute seule. Les révisions d'accès (étape 8) peuvent aussi porter sur les rôles PIM.

**Q5.** PIM crée une **attribution de rôle active**, de type **Activé**, avec une date de fin (la demande `selfActivate` passe par les mêmes contrôles que les paramètres du rôle). Les droits sont portés par les **jetons** : le portail utilise un jeton émis à la connexion, sans le nouveau rôle ; il faut obtenir un nouveau jeton (recharger, se reconnecter) pour que le rôle soit pris en compte. PIM fait une partie de ce travail (étape **Validation de l'activation**), mais certaines applications (Exchange, SharePoint, Graph PowerShell) mettent plusieurs minutes. Pour la même raison, la désactivation ne retire le rôle qu'aux jetons émis après (jusqu'à une heure pour les jetons d'accès déjà émis).

**Q6.** L'audit indique : qui (Yannick), quoi (Administrateur d'utilisateurs), quand (début, fin), l'action (**Ajouter un membre au rôle terminé (activation PIM)**, **Supprimer un membre du rôle (désactivation PIM)**), la justification saisie, et l'éventuel approbateur. C'est la réponse à l'assureur : chaque usage d'un privilège est daté et justifié. Désactiver soi-même réduit la fenêtre pendant laquelle un jeton volé porterait le rôle : c'est une hygiène, comme fermer une porte derrière soi. Les journaux d'audit d'Entra ID (TP 12) contiennent les mêmes événements, catégorie **RoleManagement**.

**Q7.** Les comptes de secours servent quand tout le reste a échoué : PIM indisponible, approbateurs absents, MFA en panne, stratégie d'accès conditionnel qui bloque tout le monde. S'ils devaient activer leur rôle, ils dépendraient justement de ce qui peut être en panne. On compense par d'autres protections : mots de passe longs sous coffre, clés FIDO2, aucun usage quotidien, alerte à chaque connexion (TP 12), test trimestriel. L'alerte **Il y a trop d'administrateurs généraux** peut être réglée (**Paramètres** des alertes) ou ignorée en connaissance de cause.

**Q8.** Refus : avec **Appliquer automatiquement les résultats**, la recrue est **retirée** de `SG-Comptables` à la fin de la révision (donc perd l'accès au SAML Toolkit et à Brumea Dossiers). Oubli : **Si les réviseurs ne répondent pas** : **Aucune modification** la laisse en place ; on peut choisir **Supprimer l'accès** (plus sûr, plus risqué pour le support) ou **Appliquer les recommandations** (basées sur la dernière connexion : refus si pas de connexion depuis 30 jours). Gwenaëlle reçoit un courriel et révise sur <https://myaccess.microsoft.com> > **Révisions d'accès** : pour chaque personne, **Approuver** ou **Refuser**, avec une justification.

Résultat type de l'étape 9 (raccourci) :

```text
Role                               Principal                           Etat            Portee            Fin
----                               ---------                           ----            ------            ---
Brumea - Lecteur des applications  stagiaire.it@brumea01.onmicrosoft…  Actif permanent Tenant            permanente
Conditional Access Administrator   y.morvan@brumea01.<domaine>         Éligible        Tenant            02/03/2027 …
Directory Synchronization Accounts Sync_SRV01_3f2a…@brumea01.onmicr…   Actif permanent Tenant            permanente
Global Administrator               admin@brumea01.onmicrosoft.com      Actif permanent Tenant            permanente
Global Administrator               secours01@brumea01.onmicrosoft.com  Actif permanent Tenant            permanente
Global Administrator               secours02@brumea01.onmicrosoft.com  Actif permanent Tenant            permanente
Global Reader                      i.haddad@brumea01.<domaine>         Actif permanent Tenant            permanente
Helpdesk Administrator             stagiaire.it@brumea01.onmicrosoft…  Éligible        Tenant            30/05/2027 …
User Administrator                 s.daniel@brumea01.<domaine>         Actif permanent UA-Cabinet-Vannes permanente
User Administrator                 y.morvan@brumea01.<domaine>         Éligible        Tenant            02/03/2027 …

Etat            Nombre
----            ------
Actif permanent      7
Éligible             3
```

**9.** **PIM pour les groupes** : rendre éligible l'appartenance (ou la propriété) à un groupe, par exemple `SG-Dossiers-Lecteurs` pour un accès ponctuel à Brumea Dossiers, ou un groupe à qui des rôles Entra sont attribués (groupe « attribuable à un rôle ») pour activer plusieurs rôles d'un coup. **PIM pour les ressources Azure** : rendre Yannick éligible **Contributeur** sur `rg-brumea-identites` ou **Propriétaire** de l'abonnement, plutôt qu'actif en permanence (le RBAC Azure vu au TP 09).

**10.** Dans cet ordre : vérifier que les comptes de secours fonctionnent (connexion testée le jour même) ; rendre `admin` **éligible** à Administrateur général ; **activer** cette éligibilité une première fois pour vérifier que tout marche (MFA, approbation d'Inès) ; seulement alors retirer l'attribution **active permanente**. Le portail refuse d'ailleurs qu'on retire sa propre dernière attribution d'Administrateur général. En production, on attribue plutôt l'éligibilité à un compte d'administration dédié (`adm-…`), distinct du compte de messagerie.

**11.** L'attaquant aurait obtenu une session sur un compte **sans privilège actif**. Pour obtenir le rôle, il lui aurait fallu activer : une MFA de plus (qu'il n'a peut-être pas pu rejouer), une justification, une **approbation d'Inès** pour Administrateur général ; et l'activation aurait laissé une trace et, selon les paramètres de notification, envoyé un courriel aux administrateurs. Même en cas de succès, le rôle n'aurait duré que 2 heures. Avec un administrateur général permanent, il avait tout, tout de suite, sans bruit.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| **Privileged Identity Management** : « Vous devez disposer d'une licence P2 » | essai P2 absent ou non attribué à l'utilisateur | vérifier `LIC-Entra-P2` ; la licence de l'utilisateur éligible et de l'approbateur compte |
| `New-MgRoleManagementDirectoryRoleEligibilityScheduleRequest` : `403` | droit `RoleEligibilitySchedule.ReadWrite.Directory` absent | relancer `Connect-MgGraph` du point de départ, consentir |
| `RoleAssignmentRequestPolicyValidationFailed` | durée ou type contraire aux paramètres du rôle | durée ≤ 1 an (étape 3), ou éligibilité permanente autorisée |
| `RoleAssignmentExists` | attribution déjà présente (TP relancé) | ignorer, ou la retirer avant |
| Yannick ne voit pas **Rôles éligibles** | propagation (une à deux minutes), ou mauvais compte connecté | recharger ; vérifier l'UPN en haut à droite |
| Activation bloquée sur « Authentification multifacteur requise » | session sans MFA | se reconnecter avec le TAP |
| Rôle activé mais **+ Nouvel utilisateur** toujours grisé | jeton antérieur à l'activation | recharger, se déconnecter et se reconnecter |
| Le rôle a expiré pendant le déjeuner | durée choisie inférieure à 2 h | réactiver (le TAP de 2 h est peut-être expiré : `Nouveau-Tap`) |
| `Remove-MgRoleManagementDirectoryRoleAssignment` : `Forbidden` / « cannot remove » | l'attribution est gérée comme planification PIM | `New-MgRoleManagementDirectoryRoleAssignmentScheduleRequest` avec `action = "adminRemove"` (mêmes `principalId`, `roleDefinitionId`, `directoryScopeId`) |
| Alertes vides | analyse pas encore faite | **Analyser**, attendre une minute |
| Révision d'accès : bouton **Créer** grisé | nom manquant ou réviseur non choisi | onglet **Vérifier + créer** |
