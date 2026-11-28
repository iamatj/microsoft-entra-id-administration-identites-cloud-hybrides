# Correction du TP 04 – Identité hybride : Entra Connect Sync et Cloud Sync

Fichier corrigé : `solutions/04-identite-hybride/scripts/verifier-avant-synchro.ps1`, à copier à la racine dans `scripts/`. Pour comparer : `git diff --no-index solutions\04-identite-hybride\scripts\verifier-avant-synchro.ps1 scripts\verifier-avant-synchro.ps1`.

État attendu en fin de TP :

| Où | Quoi |
|----|------|
| Forêt `brumea.local` | suffixe UPN `brumeaNN.<domaine-du-lab>` ; les 13 comptes de `OU=Brumea` en `<sam>@brumeaNN.<domaine-du-lab>` ; `accueil@` seulement sur `k.lefloch` |
| SRV01 | Microsoft Entra Connect Sync (PHS, OU `Siege`, `Cabinets`, `Groupes`, `Postes`) ; agent de provisionnement Cloud Sync (gMSA `provAgentgMSA`) |
| Tenant | 10 utilisateurs et 5 groupes `GG-…` par Entra Connect ; `n.kerbrat` et `e.cariou` par Cloud Sync ; un seul Julien Martin (l'ancien compte cloud, désormais synchronisé) |

## Déroulé attendu

| Heure | Étape | Point de contrôle |
|-------|-------|-------------------|
| 12h00 | 1. Vérification | 14 problèmes détectés |
| 12h12 | 2. Suffixe UPN | il ne reste que l'adresse en double |
| 12h20 | 3. Julien Martin, KDS | `Mail` du compte cloud aligné ; clé KDS présente |
| 12h25 | 4. Téléchargement | assistant ouvert sur la page d'accueil |
| 12h30 | déjeuner | |
| 13h30 | 5. Assistant | **Configuration terminée** |
| 13h55 | 6. Première synchro | 10 utilisateurs, 5 groupes |
| 14h10 | 7. Soft match | un seul Julien Martin, même `Id`, `OnPremisesSyncEnabled` |
| 14h20 | 8. PHS et delta | connexion de Paul Tanguy ; `JobTitle` de Maëlle mis à jour ; refus côté cloud |
| 14h35 | 9. Portail et Health | état **Activé** ; Health **Sain** (ou pas encore de données) |
| 14h45 | 10. Agent Cloud Sync | agent **actif**, gMSA créé |
| 15h05 | 11. Configuration Quimper | configuration activée, étendue = Quimper |
| 15h15 | pause | premier cycle Cloud Sync |
| 15h30 | 12. Quimper et doublon | conflit vu sur `e.cariou`, corrigé |
| 15h45 | fin | théorie du chapitre 6 |

## Réponses

**Q1.** `brumea.local` n'est pas un domaine vérifié du tenant (et ne peut pas l'être). Entra Connect remplace alors le suffixe par le domaine initial : les comptes arrivent en `j.martin@brumeaNN.onmicrosoft.com`. Les salariés devraient se connecter au cloud avec une adresse qu'ils ne connaissent pas, différente de leur adresse de messagerie ; et il faudrait tout changer plus tard (profils Office, OneDrive, applications). L'assistant le signale (`Non ajouté`) : c'est pour cela qu'il demande de cocher « Continuer sans faire correspondre… ».

**Q2.** Rien pour l'ouverture de session avec `BRUMEA\j.martin` : elle utilise le `sAMAccountName`. Ceux qui ouvrent leur session avec l'UPN (`j.martin@brumea.local`) devront utiliser le nouveau. Les applications qui stockent l'UPN (certains logiciels métier, des profils Outlook) peuvent être touchées. Côté cloud, c'est un avantage : le salarié a **le même identifiant partout** (UPN = adresse de messagerie = identifiant Microsoft 365), ce que Microsoft recommande.

**Q3.** **Correspondance souple** (soft match) : à la première synchronisation d'un objet AD, Entra Connect cherche un compte cloud **non synchronisé** qui a la même adresse SMTP principale (ou le même UPN) ; s'il le trouve, il le « prend » : le compte cloud devient synchronisé et l'AD en devient la source. **Correspondance stricte** (hard match) : par l'ancre source ; on écrit à l'avance dans le compte cloud l'`OnPremisesImmutableId` qui correspond à l'objet AD (son `ms-DS-ConsistencyGuid` ou `objectGUID` en base64) : la correspondance est exacte, quelle que soit l'adresse. Le risque de la correspondance souple : quelqu'un qui peut créer un compte dans l'AD avec la bonne adresse prend le contrôle d'un compte cloud (son mot de passe est écrasé par celui de l'AD). Microsoft bloque la correspondance avec les comptes cloud qui ont un rôle d'administration, et permet de la désactiver complètement après la migration (`BlockSoftMatch` dans les options de synchronisation : `Update-MgDirectoryOnPremiseSynchronization`).

**Q4.** `Comptes-Service` contient des comptes techniques de l'AD (`svc-sauvegarde`) : ils n'ont rien à faire dans le cloud. Les synchroniser donnerait une identité cloud à un compte dont le mot de passe ne change jamais et est connu de plusieurs personnes : une porte d'entrée de plus. Le principe : on ne synchronise que ce qui a besoin d'exister dans le cloud. `Quimper` est un cabinet racheté : dans la réalité, il a son propre AD, dans une autre forêt, sans relation d'approbation. Cloud Sync est fait pour ça : un agent léger par forêt, tout configuré dans le cloud, sans serveur de synchronisation lourd. On le simule ici par une OU, en la confiant à Cloud Sync.

**Q5.** `MSOL_<code>` (AD DS Connector account) : lit l'AD (utilisateurs, groupes, ordinateurs) et y écrit en retour si on active l'écriture différée ; il a reçu les droits **Répliquer les changements de l'annuaire** et **Répliquer tous les changements de l'annuaire** sur le domaine, indispensables pour lire les hachages de mot de passe (PHS). C'est un compte sensible : qui le contrôle peut extraire les hachages de tout l'AD. `Sync_SRV01_<code>@brumeaNN.onmicrosoft.com` (Microsoft Entra Connector account) : écrit dans Entra ID ; il a le rôle **Comptes de synchronisation d'annuaires** (Directory Synchronization Accounts), utilisable seulement par le service de synchronisation. Les deux mots de passe sont générés et gardés par Entra Connect. Il faut protéger SRV01 comme un contrôleur de domaine (niveau 0).

**Q6.** Le mot de passe cloud est **remplacé** par le hachage de celui de l'AD : Julien se connecte désormais avec son mot de passe Windows. Tout ce qui est propre au compte cloud est **conservé**, puisque c'est le même objet (même `Id`) : licences, appartenance aux groupes cloud, boîte aux lettres, OneDrive, méthodes MFA. Les attributs que l'AD fournit (nom, fonction, service, UPN, `mail`) sont écrasés par ceux de l'AD. C'est tout l'intérêt de la correspondance : pas de second compte, pas de données à migrer.

**Q7.** Entra Connect lit dans l'AD le hachage NT (MD4) du mot de passe, le transforme (sel par utilisateur et 1 000 itérations de HMAC-SHA256, PBKDF2) puis l'envoie à Entra ID par HTTPS. Le mot de passe en clair ne circule jamais, et le hachage NT d'origine non plus. Entra ID compare ensuite le hachage du mot de passe saisi. Désactiver un compte dans l'AD : l'attribut `accountEnabled` passe à `False` au **prochain cycle** de synchronisation (jusqu'à 30 minutes, ou tout de suite avec un `Start-ADSyncSyncCycle -PolicyType Delta`). Entre-temps, le compte peut encore se connecter au cloud : en cas de départ conflictuel, désactiver aussi dans le cloud n'est pas possible (source AD) ; on lance un cycle delta, puis on **révoque les sessions** (`Revoke-MgUserSignInSession`). Avec PTA, le blocage serait immédiat.

**Q8.** **Delta** : ne traite que les changements depuis le dernier cycle ; c'est ce que fait le planificateur toutes les 30 minutes, et ce qu'on lance à la main après une modification. **Initial** (synchronisation complète) : relit tout ; à utiliser après un changement de configuration (filtrage par OU, règles de synchronisation, ajout d'un attribut) : sinon, les objets nouvellement dans l'étendue ne seraient pris qu'à leur prochaine modification.

**Q9.** Connect Health surveille **depuis le cloud**, sans ouvrir de session sur SRV01 : alertes envoyées par courriel (service arrêté, synchronisation qui n'a pas tourné, erreurs d'export), historique des opérations, liste et détail des **erreurs de synchronisation** (conflits d'attributs en double, comme à l'étape 12), et surveillance des serveurs ADFS ou des DC si on y installe ses agents. Le Synchronization Service Manager ne montre que l'état local, à qui se connecte au serveur. Connect Health demande une licence **Entra ID P1** (ou P2).

**Q10.** Le mot de passe d'un gMSA est généré par l'AD (240 caractères), changé automatiquement tous les 30 jours, et seuls les serveurs autorisés peuvent le récupérer : personne ne le connaît, personne ne doit le changer. L'agent n'a ainsi aucun secret à garder, contrairement à `svc-sauvegarde` (TP 02). En production : l'agent Cloud Sync s'installe sur des serveurs membres dédiés, **au moins deux** (trois recommandés) par forêt pour la haute disponibilité, et pas sur le serveur Entra Connect, qu'on veut le plus simple possible. Ici, on les cumule sur SRV01 faute de machines.

**Q11.** Les deux comptes portaient `accueil@`. Kévin Le Floch est arrivé le premier (Entra Connect, à 13h55) : Entra ID lui a attribué l'adresse. Quand Erwan Cariou est arrivé (Cloud Sync, après 15h05), l'adresse était déjà prise : c'est lui qui a reçu l'erreur. Depuis 2016, Entra ID applique la **résilience des attributs en double** (Duplicate Attribute Resiliency) : au lieu de refuser tout le compte, il le crée et met seulement l'attribut fautif en quarantaine, avec une erreur `PropertyConflict` visible dans `OnPremisesProvisioningErrors`, dans Connect Health et dans les journaux d'approvisionnement. L'unicité est vérifiée par **Entra ID**, sur tout le tenant, quel que soit le moteur qui écrit : deux moteurs différents ne contournent pas la règle. Le cas est le même que l'erreur classique `AttributeValueMustBeUnique` d'Entra Connect.

**Q12.**
- **PHS** (synchronisation du hachage de mot de passe) : Entra ID vérifie lui-même le mot de passe à partir du hachage synchronisé. Si SRV01 tombe, les connexions continuent (seules les modifications ne passent plus). Il permet aussi la détection des identifiants divulgués (TP 08).
- **PTA** (authentification directe) : Entra ID transmet le mot de passe saisi à des agents installés dans l'AD, qui le vérifient auprès d'un DC. Les règles de l'AD s'appliquent en temps réel (compte désactivé, heures de connexion). Si les agents tombent (ou s'il n'y en a qu'un et qu'il tombe), **plus personne ne se connecte au cloud** ; il en faut au moins trois.
- **Fédération** (ADFS) : Entra ID redirige l'utilisateur vers la ferme ADFS de Brumea, qui l'authentifie. Elle permet des scénarios rares (cartes à puce, MFA tierce), mais demande une ferme ADFS, des proxys, des certificats, une haute disponibilité. Si elle tombe, plus de connexion.

Recommandation pour Brumea : **PHS**, le plus simple et le plus résilient, celui que Microsoft recommande, avec l'**authentification unique transparente** (ou mieux, la jonction hybride et le PRT, TP 05) pour éviter de ressaisir le mot de passe au bureau. On peut activer PHS en secours d'une PTA ou d'une fédération.

**Q13.** Cloud Sync ne sait pas tout faire. Notamment, il **ne synchronise pas les objets ordinateurs** : la jonction hybride du TP 05 a besoin d'Entra Connect Sync (ou d'une configuration Cloud Sync plus récente ; à vérifier au moment du déploiement). Il ne gère pas non plus les règles de synchronisation personnalisées complexes, ni certains attributs Exchange en mode hybride. Pour une forêt principale avec postes joints hybrides, Entra Connect Sync reste le choix courant ; Cloud Sync convient très bien aux forêts secondaires (rachats, filiales) et remplace progressivement Entra Connect quand les fonctions nécessaires y sont disponibles.

**Q14.** Non, ce n'est pas une sauvegarde : c'est un miroir. Si l'OU `Cabinets` est supprimée, Entra Connect supprime les comptes correspondants dans le cloud au cycle suivant (ils partent dans la corbeille Entra ID, 30 jours). Ce qui limite les dégâts : la **prévention des suppressions accidentelles** d'Entra Connect, active par défaut, qui bloque l'export si plus de **500** suppressions sont en attente (seuil réglable : à baisser chez Brumea) ; la **protection contre la suppression accidentelle** des OU (cochée par `preparer-dc01.ps1`) ; la **Corbeille AD**, qui permet de restaurer les objets avec leur GUID, donc de retrouver le même compte cloud (TP 12). Et une vraie sauvegarde de l'AD (état du système d'un DC).

## Le script corrigé

```powershell
# 1. Suffixe
$suffixe = $c.UserPrincipalName.Split("@")[-1].ToLowerInvariant()
if ($verifies -notcontains $suffixe) {
    Ajouter "UPN non routable ou non vérifié" $c.SamAccountName $c.UserPrincipalName "ajouter le suffixe $Domaine à la forêt et changer l'UPN"
}

# 3. Doublons
$adresses |
    Group-Object Adresse |
    Where-Object { @($_.Group.Compte | Sort-Object -Unique).Count -gt 1 } |
    ForEach-Object {
        $qui = ($_.Group.Compte | Sort-Object -Unique) -join ", "
        Ajouter "Adresse en double" $qui $_.Name "AttributeValueMustBeUnique : garder l'adresse sur un seul compte"
    }
```

Le `Sort-Object -Unique` sur les comptes est indispensable : le `mail` d'un compte et sa `proxyAddresses` principale sont la même adresse ; sans lui, chaque compte serait « en double avec lui-même ».

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| `Set-ADForest` : `Access is denied` | session sur SRV01 avec un compte qui n'est pas administrateur de l'entreprise | ouvrir la session en `BRUMEA\Administrateur` |
| La page de connexion de l'assistant reste blanche, ou « JavaScript requis » | configuration de sécurité renforcée d'Internet Explorer sur SRV01 | **Gestionnaire de serveur > Serveur local > Configuration de sécurité renforcée d'Internet Explorer** : **Désactivé** pour les administrateurs, puis **Précédent** et **Suivant** dans l'assistant |
| L'assistant refuse le compte `admin` | MFA non inscrite (sécurité par défaut) | s'inscrire d'abord sur <https://aka.ms/mysecurityinfo>, puis recommencer |
| **Connecter vos annuaires** : erreur sur le compte | mot de passe ou format (`BRUMEA\Administrateur`, pas `Administrateur`) | ressaisir |
| Assistant : `TLS 1.2 is not enabled` | prérequis .NET | relancer `lab\preparer-srv01.ps1` (étape TLS), redémarrer SRV01 |
| **Paramètres rapides** cliqués par erreur | toute la forêt synchronisée, y compris `Quimper` | relancer l'assistant : **Configurer > Personnaliser les options de synchronisation > Filtrage domaine/unité d'organisation**, décocher `Quimper` et `Comptes-Service`, puis `Lancer-ADSync "Start-ADSyncSyncCycle -PolicyType Initial"` ; **avant** de configurer Cloud Sync |
| `Lancer-ADSync` : `The specified module … was not loaded` | Entra Connect pas encore installé, ou chemin différent | `Get-ChildItem 'C:\Program Files\Microsoft Azure AD Sync\Bin\ADSync'` ; terminer l'assistant |
| `Start-ADSyncSyncCycle` : `Sync is already running` | un cycle tourne déjà | attendre une minute, relancer |
| Deux Julien Martin | adresses différentes au moment du premier cycle | supprimer le doublon **créé par la synchronisation** est délicat : demander au formateur. La méthode propre : sortir `j.martin` de l'étendue (le déplacer dans `Comptes-Service`), cycle delta (le doublon part dans la corbeille), le supprimer définitivement de la corbeille, aligner l'adresse du compte cloud, remettre `j.martin` dans `Cabinets/Rennes`, cycle delta |
| Julien Martin a gardé l'UPN `julien.martin@…onmicrosoft.com` | synchronisation des UPN des comptes gérés désactivée | `Update-MgUser -UserId <Id> -UserPrincipalName "j.martin@$Domaine"` (autorisé sur un compte synchronisé pour l'UPN) |
| Paul Tanguy : mot de passe refusé | PHS pas encore passé (2 min), ou faute de frappe | attendre ; vérifier dans l'**Observateur d'événements > Application**, source `Directory Synchronization`, événements 656 et 657 |
| Agent Cloud Sync : échec à **Créer un gMSA** | clé racine KDS absente ou pas encore effective | étape 3 ; puis relancer `AADConnectProvisioningAgentWizard.exe` (dossier `C:\Program Files\Microsoft Azure AD Connect Provisioning Agent`) |
| Agent **inactif** dans le portail | service arrêté ou proxy | `Restart-Service AADConnectProvisioningAgent` |
| `e.cariou` sans erreur ni adresse `accueil@` | lab sans domaine personnalisé et proxyAddresses supprimées, ou correction déjà faite | vérifier `Get-ADUser e.cariou -Properties proxyAddresses` |
| `OnPremisesProvisioningErrors` vide mais l'approvisionnement à la demande échoue avec `AttributeValueMustBeUnique` | selon le moteur, l'erreur est remontée par le journal d'approvisionnement plutôt que sur le compte | même correction dans l'AD, puis approvisionner à nouveau |

## Bonus

L'écriture différée du mot de passe ajoute au compte `MSOL_…` les droits **Réinitialiser le mot de passe** et **Modifier le mot de passe** sur les comptes synchronisés. La PTA demande des agents sur des serveurs membres, en sortie HTTPS seulement. Dans le métaverse, `j.martin` a un objet par connecteur, liés par l'ancre source (`ms-DS-ConsistencyGuid` → `sourceAnchor` → `OnPremisesImmutableId`).
