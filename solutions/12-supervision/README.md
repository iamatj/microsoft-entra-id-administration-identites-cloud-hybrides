# Correction du TP 12 – Supervision et récupération

Fichier corrigé : `solutions/12-supervision/scripts/journal-audit-24h.ps1` (à copier dans `scripts/`).

## Déroulé attendu

| Étape | Durée | État à la fin |
|-------|-------|---------------|
| 1 | 7 min | corbeille AD activée ; `Equipe-Lorient`, Yanis Bellec et Anne Guillou supprimés |
| 2 | 10 min | codes d'échec relevés, connexions non interactives vues |
| 3 | 10 min | auteurs des trois suppressions identifiés |
| 4 | 12 min | les trois objets restaurés, Anne avec le même `Id` |
| 5 | 6 min | rapports et journaux d'approvisionnement vus, démonstration suivie |
| 6 | 10 min | `scripts/journal-audit-24h.ps1` fonctionne |

## Réponses

**Q1.** Sans corbeille, un objet supprimé devient une **pierre tombale** (*tombstone*) : l'AD lui retire presque tous ses attributs (appartenance aux groupes, adresse, téléphone…) et ne garde que le minimum pour la réplication. Activer la corbeille ensuite ne fait pas revenir ces attributs : la corbeille garde les objets supprimés **complets** (état *deleted object*), mais seulement ceux supprimés **après** son activation. On ne peut pas la désactiver : c'est une modification irréversible de la forêt (niveau fonctionnel Windows Server 2008 R2 minimum). Durée de conservation : `msDS-DeletedObjectLifetime`, 180 jours par défaut.

**Q2.** Codes fréquents dans le lab :

| Code | Signification | Provoqué par |
|------|---------------|--------------|
| `50126` | identifiant ou mot de passe incorrect | une faute de frappe, n'importe quel TP |
| `50074` / `50076` | authentification forte (MFA) requise | `CA001` / `CA002` (TP 07), première connexion d'un compte |
| `50079` | l'utilisateur doit inscrire une méthode de MFA | TP 06, TP 07 |
| `53003` | accès bloqué par une stratégie d'accès conditionnel | `CA003` (Tor, TP 08) |
| `50105` | utilisateur non affecté à l'application | test SAML en `admin` (TP 10) |
| `50011` | URI de redirection non correspondante | `config.env` mal rempli (TP 10) |
| `7000215` | secret client non valide | ID du secret copié à la place de la valeur (TP 10) |

Une connexion **non interactive** est faite par un client **au nom** de l'utilisateur, sans que celui-ci tape quoi que ce soit : renouvellement d'un jeton d'accès avec le jeton d'actualisation, application qui appelle une API en arrière-plan (Outlook, Teams, le portail lui-même). Elles sont bien plus nombreuses que les interactives et indispensables pour une enquête : un jeton volé ne laisse que des connexions non interactives. Les connexions de **principal de service** sont celles d'applications sans utilisateur (flux d'informations d'identification du client, par exemple Entra Connect récent ou un script avec certificat) ; celles d'**identité managée**, celles des ressources Azure (rien dans le lab tant que `id-brumea-sauvegarde` n'est rattachée à aucune ressource).

**Q3.** D'après le journal d'audit Entra ID : le **compte de synchronisation** d'Entra Connect (`Sync_SRV01_…`, ou l'application *Microsoft Entra Connect* / *Microsoft Azure AD Connect Sync*). Il n'a fait que répercuter la suppression dans le cloud. La réalité est dans l'**AD** : c'est `BRUMEA\Administrateur` (vous) qui a supprimé l'objet sur DC01. La preuve se cherche dans le **journal de sécurité** des contrôleurs de domaine (événement `4726`, « Un compte d'utilisateur a été supprimé », si la stratégie d'audit **Gestion des comptes d'utilisateur** est activée), idéalement centralisé (Microsoft Defender for Identity, Sentinel avec l'agent sur les DC). Pour `Equipe-Lorient` et Yanis : `admin@…`, via l'application `Microsoft Graph Command Line Tools`, avec votre adresse IP.

**Q4.** Anne est **synchronisée** : sa source d'autorité est l'AD. Restaurée dans le cloud seule, elle redeviendrait un objet sans correspondant dans l'AD : à la synchronisation suivante, Entra Connect la supprimerait à nouveau, ou elle resterait « orpheline », synchronisée de nulle part, impossible à modifier. Restaurée dans l'AD par la corbeille, elle garde son **objectGUID**, donc son ancre source (`ms-DS-ConsistencyGuid` / `ImmutableId`) : Entra Connect la reconnaît et Entra ID **restaure l'objet supprimé** au lieu d'en créer un nouveau. Elle retrouve le même `Id`, donc ses licences (via `LIC-Entra-P2`), ses appartenances aux groupes cloud, ses affectations d'applications, ses méthodes d'authentification (MFA inscrite), sa boîte aux lettres et ses fichiers OneDrive s'ils existent. Côté AD, la corbeille a aussi rendu ses groupes (`GG-Direction`). `SG-Comptables` est un **groupe de sécurité** cloud : seuls les **groupes Microsoft 365** passent par la corbeille de 30 jours. Un groupe de sécurité supprimé l'est définitivement : il faut le recréer (nouvel `Id`) et refaire à la main toutes ses affectations (applications, licences, stratégies, révisions d'accès).

**Q5.** En exportant les journaux **avant** qu'ils expirent : paramètre de diagnostic vers Log Analytics (`law-brumea`, rétention de 90 jours à 2 ans, puis archive jusqu'à 12 ans), vers un compte de stockage (archivage bon marché), ou vers un hub d'événements pour un SIEM tiers. En septembre, Inès lance une requête KQL sur `SigninLogs` et `AADNonInteractiveUserSignInLogs` filtrée sur l'UPN d'Anne et sur mars. **Microsoft Sentinel**, le SIEM de Microsoft, s'installe sur un espace Log Analytics : il ajoute des connecteurs (Entra ID, Defender, l'AD via les DC, pare-feu…), des règles d'analyse qui créent des **incidents** (connexion d'un compte de secours, voyage impossible corrélé avec une activité suspecte), des classeurs et des playbooks (réponse automatique : désactiver un compte, révoquer ses sessions). **Entra ID Governance** couvre le cycle de vie : workflows d'arrivée et de départ, packages d'accès, révisions d'accès avancées.

**Q6.** Selon ce qui a eu lieu dans les dernières 24 heures : `Add member to role` / `Remove member from role` (TP 11, activations et désactivations PIM, conversion du stagiaire), `Add eligible member to role`, `Update policy` ou `Update conditional access policy` (TP 08 à 11), `Reset password (by admin)` (TP 08 à 10), `Consent to application` et `Add service principal credentials` (TP 10), `Restore user`, `Restore group`. Pour une exécution quotidienne : une **tâche planifiée** sur SRV01 qui lance `pwsh -File scripts\journal-audit-24h.ps1 -Csv …` avec une authentification **non interactive** (application inscrite avec un **certificat** et l'autorisation d'application `AuditLog.Read.All`, `Connect-MgGraph -ClientId … -CertificateThumbprint …`), puis un envoi du résultat par courriel (`Send-MgUserMail`, autorisation `Mail.Send` restreinte à une boîte). Mieux encore : une règle d'alerte Log Analytics ou Sentinel, qui ne dépend pas d'un serveur.

Résultat type :

```text
=== Journal d'audit : 214 événement(s) depuis 24 h ===
Nombre Categorie / activite
------ --------------------
    38 UserManagement, Update user
    21 RoleManagement, Add member to role completed (PIM activation)
…
=== Événements sensibles : 9 ===
Date                Activite                  Par                         Cible
----                --------                  ---                         -----
…                   Delete group              admin@brumea01.onmicro…     Equipe-Lorient
…                   Delete user               admin@brumea01.onmicro…     y.bellec@brumea01.<domaine>
…                   Delete user               Sync_SRV01_3f2a…            a.guillou@brumea01.<domaine>
…                   Restore group             admin@brumea01.onmicro…     Equipe-Lorient
…                   Restore user              admin@brumea01.onmicro…     y.bellec@brumea01.<domaine>
```

**7.** À Tom : « Le groupe Equipe-Lorient a été supprimé vendredi à 14h31 par le compte d'administration `admin`, lors d'un exercice. Il a été restauré à 14h45 depuis la corbeille, avec sa boîte partagée, son calendrier et ses membres. Rien n'est perdu, et la suppression d'un groupe déclenche désormais une alerte. » À Gwenaëlle : « Le compte d'Anne Guillou a été supprimé dans l'AD jeudi soir pendant le ménage des comptes, puis la synchronisation l'a supprimé dans le cloud. Nous l'avons restauré dans l'AD avec la corbeille, et la synchronisation l'a rétabli à l'identique : mêmes accès, mêmes licences, même MFA. Le ménage des comptes passera désormais par une liste validée par la direction. » (Heures selon votre journal.)

**8.** En envoyant les journaux de connexion dans Log Analytics (TP 08) et en créant une **règle d'alerte** sur `SigninLogs | where UserPrincipalName startswith "secours"` (ou mieux, sur leurs `UserId`, qui ne changent pas), fréquence 5 minutes, action : courriel et SMS à Inès et Yannick (bonus). Avec Sentinel, une règle d'analyse équivalente crée un incident. Microsoft recommande aussi de surveiller les **échecs** de connexion de ces comptes.

**9.** Après 30 jours, l'objet est **supprimé définitivement** par Entra ID : plus de restauration possible. Pour un utilisateur, il faut le recréer (nouvel `Id`) ; ses données Microsoft 365 suivent leurs propres règles de rétention (boîte inactive si une stratégie de rétention s'applique). **Supprimer définitivement** fait la même chose immédiatement : aucune corbeille, aucun retour en arrière ; d'où l'intérêt de réserver cette action à peu de personnes, et de la surveiller dans le journal d'audit (`Hard delete user`, `Hard delete group`).

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| `Get-ADDomain -Server DC01` : module introuvable | RSAT AD absent de SRV01 | `Install-WindowsFeature RSAT-AD-PowerShell` (dans Windows PowerShell en administrateur) |
| `Enable-ADOptionalFeature` : accès refusé | session non ouverte en `BRUMEA\Administrateur` | rouvrir la session sur SRV01 avec ce compte |
| `Start-ADSyncSyncCycle` : `Busy` | une synchronisation est en cours | attendre une minute, relancer |
| Anne absente des **Utilisateurs supprimés** | synchronisation pas encore passée | relancer la synchronisation delta ; vérifier `Get-ADUser a.guillou` (doit échouer) |
| Ligne absente du journal d'audit | délai d'ingestion | revenir quelques minutes plus tard |
| `Restore-MgDirectoryDeletedItem` : `Request_ResourceNotFound` | mauvais `Id` (celui d'un autre objet) | `Get-MgDirectoryDeletedItemAsUser -All` et reprendre l'`Id` affiché |
| `Restore-MgDirectoryDeletedItem` : conflit d'UPN ou d'adresse | un objet a été recréé avec le même UPN | renommer ou supprimer le doublon, puis restaurer |
| `Get-ADObject … -IncludeDeletedObjects` ne renvoie rien | corbeille activée **après** la suppression | objet en pierre tombale : réanimation partielle (`Restore-ADObject` sur l'objet de `CN=Deleted Objects`, attributs perdus) ou recréation ; c'est la Q1 |
| Anne revient avec un **nouvel** `Id` | objet AD recréé au lieu d'être restauré (nouvel `objectGUID`) | supprimer le nouveau compte cloud, restaurer l'ancien depuis la corbeille Entra et faire une correspondance (*hard match*) sur `ImmutableId` |
| `Get-MgAuditLogSignIn` : `Authentication_RequestFromNonPremiumTenantOrB2CTenant` | pas de licence P1/P2 | vérifier l'essai P2 |
| Le script s'arrête sur `TODO 1` | squelette non complété | voir la correction |
