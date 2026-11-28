# Correction du TP 07 – Accès conditionnel

Fichiers corrigés : `solutions/07-acces-conditionnel/scripts/exporter-politiques-ac.ps1` (à copier dans `scripts/`) et `solutions/07-acces-conditionnel/ac/` (l'export attendu en fin de TP). Dans ces JSON, les identifiants des comptes de secours (`3c2f9a71-…-9e01` et `…-9e02`), du groupe `DYN-Paie` et de l'emplacement `Pays-autorises` sont ceux d'un tenant d'exemple : les vôtres diffèrent. Les identifiants de rôles (`62e90394-…` pour Administrateur général, etc.) sont les mêmes dans tous les tenants.

Pour comparer votre export à la correction : `git diff --no-index --stat solutions/07-acces-conditionnel/ac ac` (seules les lignes d'identifiants doivent différer).

## Déroulé attendu

| Étape | Durée | État à la fin |
|-------|-------|---------------|
| 1 | 4 min | sécurité par défaut désactivée |
| 2 | 14 min | `secours01`, `secours02` administrateurs généraux, MFA inscrite, connexion testée |
| 3 | 7 min | `Pays-autorises` (9 pays + le pays du centre de données du lab si besoin) |
| 4 | 10 min | `CA001` **activée** avant le déjeuner |
| 5 | 8 min | `CA002` en rapport uniquement, une connexion de y.morvan |
| 6 | 9 min | `CA003` en rapport uniquement |
| 7 | 12 min | `CA004`, `CA005` créées par Graph |
| 8 | 8 min | tableau What If rempli |
| 9 | 14 min | `CA001` à `CA004` activées, `CA005` en rapport uniquement |
| 10 | 9 min | `ac/` contient 6 fichiers |

## Réponses

**Q1.** Plus rien côté tenant : ni sécurité par défaut, ni stratégie, ni MFA par utilisateur (migrée au TP 06). Seule reste l'**MFA obligatoire imposée par Microsoft** pour accéder aux portails d'administration (Azure, Entra, Intune) et, progressivement, aux outils en ligne de commande. Elle ne protège ni les autres applications (Outlook, Teams, SharePoint), ni les utilisateurs. D'où l'enchaînement rapide : désactiver, créer les comptes de secours, activer `CA001` avant la pause. En production, on prépare toutes les stratégies en rapport uniquement **avant** de désactiver la sécurité par défaut (le portail l'autorise), puis on bascule les deux dans la même minute.

**Q2.** Deux comptes, pour qu'une seule défaillance (téléphone perdu, clé FIDO2 cassée, personne absente) ne suffise pas à tout perdre ; ils sont conservés séparément. Pas de compte synchronisé : si l'AD, Entra Connect ou la synchronisation des mots de passe tombe, le compte doit encore marcher ; un compte synchronisé peut aussi être désactivé ou supprimé depuis l'AD, qui serait alors une porte d'entrée vers le tenant. Pas de domaine personnalisé : une erreur DNS ou une fédération mal réglée ne doit pas l'empêcher de se connecter. Test : au moins tous les trois mois, et après chaque changement important de l'accès conditionnel ; chaque connexion d'un compte de secours doit aussi déclencher une alerte (TP 12 : règle sur le journal de connexion).

**Q3.** « Inconnu » = adresses qu'on ne sait pas géolocaliser (certaines plages IPv6, des réseaux satellites ou récents). Cochée, l'emplacement les considère comme autorisées : `CA003` les laisserait passer. Décochée, elles sont bloquées, ce qui peut gêner quelques utilisateurs légitimes (on le voit dans le journal, résultat de `CA003` avec le pays vide). Un salarié en télétravail derrière le VPN de Brumea sort par l'adresse publique du VPN (le siège de Rennes) : c'est elle que voit Entra ID, pas celle de sa box. Inversement, avec un tunnel fractionné (*split tunneling*), Microsoft 365 passe par sa box.

**Q4.** Un groupe « Administrateurs » se désynchronise de la réalité : un rôle attribué à quelqu'un qui n'est pas dans le groupe n'est pas protégé. Cibler les rôles suit automatiquement les attributions. Avec PIM (TP 11), un rôle **éligible** n'est pas encore un rôle : la stratégie s'applique quand le rôle est **activé**, c'est-à-dire au jeton suivant. C'est pourquoi on exige aussi la MFA à l'activation dans PIM. Microsoft recommande au minimum les 14 rôles cités (modèle « Exiger l'authentification multifacteur pour les administrateurs »).

**Q5.** `Tous les utilisateurs` inclut aussi les **invités** (`consultant.externe`, qui fera la MFA dans son propre tenant ou dans le vôtre), les comptes cloud du prestataire (`stagiaire.it`, ex-`julien.martin`), les recrues et les comptes synchronisés. Il n'inclut pas les principaux de service ni les identités managées (couverts par l'accès conditionnel pour les identités de charge de travail, licence à part). Le compte de synchronisation d'Entra Connect (`Sync_SRV01_…`, rôle **Comptes de synchronisation d'annuaire**) se connecte sans interaction toutes les 30 minutes : il ne peut pas répondre à une MFA, et la synchronisation s'arrêterait. Les versions récentes d'Entra Connect s'authentifient par une application plutôt que par ce compte ; l'exclusion reste recommandée tant que le compte existe.

**Q6.** La liste des pays « dangereux » est infinie et change ; celle des pays où Brumea travaille est courte et connue. C'est le principe de la liste d'autorisation. Non, `CA003` n'arrête pas un VPN commercial situé en France, ni un nœud de sortie Tor à Paris : il réduit la surface (les attaques de masse viennent souvent de l'étranger), mais la MFA (`CA002`) et le risque de connexion (TP 08, détection « adresse IP anonyme ») restent indispensables.

**Q7.** L'authentification héritée : protocoles qui envoient le mot de passe à chaque requête et ne savent pas afficher une page de MFA (POP, IMAP, SMTP authentifié, Exchange ActiveSync en authentification de base, anciens clients Office). Un attaquant qui a le mot de passe s'en sert justement pour contourner la MFA : `CA002` ne peut rien exiger d'un client qui ne sait pas la faire, d'où le blocage. Microsoft a désactivé l'authentification de base dans Exchange Online, mais la stratégie couvre aussi les autres services et les exceptions. `CA005` reste en rapport uniquement : il n'y a pas d'Intune dans le lab (aucun appareil « conforme ») et seul PC01 est joint hybride ; l'activer bloquerait les gestionnaires de paie sur tout autre appareil, y compris le navigateur de SRV01. On l'observera plusieurs semaines dans le journal, après le déploiement d'Intune.

**Q8.**

| Cas | Stratégies qui s'appliqueront | Contrôle |
|-----|-------------------------------|----------|
| A – y.morvan, France | `CA002` (rapport uniquement) | MFA |
| B – y.morvan, Brésil | `CA002`, `CA003` (rapport uniquement) | MFA, Bloquer : le blocage l'emporte |
| C – secours01, Brésil | aucune | — ; raison : **Utilisateurs et groupes** (exclu) pour toutes |
| D – p.tanguy, France, Windows | `CA002`, `CA005` (rapport uniquement) | MFA, appareil conforme ou joint hybride |
| E – y.morvan, Exchange ActiveSync | `CA002`, `CA004` (rapport uniquement) | MFA, Bloquer |

Si `p.tanguy` n'apparaît pas dans `CA005` : il n'est pas encore membre de `DYN-Paie` (attribut `department` = `Paie` absent dans le cloud, ou groupe en cours de calcul). Vérifiez avec `Get-MgGroupMember -GroupId $Paie.Id`. Au moment où vous faites What If, `CA001` est déjà activée : pour y.morvan, elle figure dans **Stratégies qui ne s'appliqueront pas** (raison **Utilisateurs et groupes** : pas de rôle).

**Q9.** Résultats possibles dans l'onglet **Rapport uniquement** : **Rapport uniquement : succès** (les conditions sont remplies et les contrôles l'auraient été, par exemple MFA déjà faite), **Rapport uniquement : échec** (la stratégie aurait bloqué ou exigé un contrôle non satisfait), **Rapport uniquement : non appliqué** (conditions non remplies), **Rapport uniquement : interruption utilisateur** (le contrôle aurait demandé une action à l'utilisateur, une MFA par exemple). Avant d'activer `CA002` chez Brumea : laisser tourner au moins une à deux semaines ; compter les **échecs** et les **interruptions** par utilisateur et par application ; s'assurer que chaque utilisateur concerné a inscrit une méthode (rapport du TP 06, `scripts/rapport-methodes.ps1`) ; repérer les comptes techniques (imprimantes qui envoient des courriels, scanners, comptes de service) qui ne peuvent pas faire de MFA ; prévenir les salariés (Gwenaëlle : pas d'appels au support en pleine saison fiscale). Le classeur **Insights et rapports de l'accès conditionnel** fait ces calculs, à condition d'envoyer les journaux dans Log Analytics (TP 08).

**Q10.** Il faut remplacer les identifiants propres au tenant source : `excludeUsers` (les comptes de secours de l'autre tenant), `includeGroups` (`DYN-Paie` n'a pas le même identifiant), `excludeLocations` (créer d'abord l'emplacement, à partir de `emplacement-Pays-autorises.json`, et reprendre son nouvel identifiant). Un outil comme Microsoft365DSC ou un pipeline maison remplace ces identifiants par des noms à l'export et refait la correspondance à l'import. Les identifiants de rôles, eux, sont universels.

**11.** Toutes les stratégies qui s'appliquent sont évaluées ensemble, sans ordre ni priorité (contrairement à des règles de pare-feu). Les contrôles s'additionnent : l'utilisateur doit satisfaire la MFA **et** l'appareil conforme. Un seul **Bloquer** l'emporte sur tout. Les exclusions l'emportent sur les inclusions dans une même stratégie.

**12.** Une stratégie créée en **Rapport uniquement** et lue dans le journal avant activation ; un test dans **What If** ; l'exclusion de deux comptes de secours testés ; un onglet de secours ouvert pendant l'activation ; et ne pas activer un vendredi soir. Le message « Ne vous verrouillez pas ! » du portail est un dernier garde-fou, pas une méthode.

**13.** Microsoft crée des **stratégies gérées par Microsoft** dans les tenants qui ont des licences P1/P2 (MFA pour les administrateurs, MFA pour la MFA par utilisateur héritée, blocage du flux de code d'appareil, etc.). Elles naissent en **Rapport uniquement**, puis Microsoft les active automatiquement après un préavis (environ 90 jours) si personne ne les a touchées. On peut les désactiver ou les modifier (exclusions, cibles), pas les supprimer. Oui : il faut y exclure les comptes de secours, comme partout.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| Le portail refuse « Activé » : « La sécurité par défaut doit être désactivée » | étape 1 non faite | désactiver la sécurité par défaut |
| `New-MgIdentityConditionalAccessPolicy` : `403` | la session Graph n'a pas `Policy.ReadWrite.ConditionalAccess` | `Disconnect-MgGraph`, puis `Connect-MgGraph` du point de départ, consentir |
| `New-MgIdentityConditionalAccessPolicy` : `1037 / The policy contains invalid users` ou `400` | `$Secours` vide (session relancée après le déjeuner) | `$Secours = Get-MgUser -Filter "startswith(userPrincipalName,'secours')"` |
| Toutes les connexions bloquées après `CA003` (code `53003`) | le pays du centre de données du lab n'est pas dans `Pays-autorises` | depuis l'onglet de secours ou `secours01` : `CA003` en **Désactivé**, ajouter le pays, réactiver |
| `secours01` bloqué à la connexion | non exclu d'une stratégie, ou MFA obligatoire du portail non inscrite | onglet **Accès conditionnel** de la connexion refusée ; inscrire Authenticator |
| La connexion de y.morvan n'apparaît pas dans le journal | délai de 2 à 15 min | utiliser sa propre connexion (`admin`), revenir plus tard |
| `y.morvan` : « Nom d'utilisateur ou mot de passe incorrect » | UPN encore en `@brumea.local` (TP 04 inachevé) ou PHS non actif | `Get-MgUser -Filter "startswith(displayName,'Yannick')" \| Select UserPrincipalName` |
| What If ne propose pas `Office 365` | libellé différent selon la version | choisir **Toutes les ressources** ou `Office 365 Exchange Online` |
| Le script s'arrête sur `TODO 1` | squelette non complété | voir `solutions/07-acces-conditionnel/scripts/exporter-politiques-ac.ps1` |
| `ConvertTo-Json` : « truncated » | profondeur insuffisante | `-Depth 20` |
