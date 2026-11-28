# Correction du TP 05 – Appareils : jonction hybride et gestion

Fichier corrigé : `solutions/05-appareils/scripts/appareils-inactifs.ps1`, à copier à la racine dans `scripts/`. Pour comparer : `git diff --no-index solutions\05-appareils\scripts\appareils-inactifs.ps1 scripts\appareils-inactifs.ps1`.

## Déroulé attendu

| Heure | Étape | Point de contrôle |
|-------|-------|-------------------|
| 16h00 | 1. Options d'appareil | SCP lu : `azureADId` = ID de locataire |
| 16h08 | 2. Jonction de PC01 | `AzureAdJoined : YES`, `DomainJoined : YES` |
| 16h20 | 3. Portail | PC01 **Joint hybride à Microsoft Entra** |
| 16h26 | 4. Portable perdu | `PC-PORTABLE-GLEBIHAN` désactivé ; refus sur PC01 |
| 16h32 | 5. Paramètres | jonction réservée à `GG-Informatique`, LAPS activé |
| 16h37 | 6. Script | le portable listé ; PC01 renvoyé vers l'AD |
| 16h45 | fin | QCM du jour 2 |

## Réponses

**Q1.** Le SCP (point de connexion de service) dit aux postes du domaine **dans quel tenant** s'inscrire : il contient le nom (`azureADName`) et l'ID (`azureADId`) du tenant. Un poste joint au domaine le lit par LDAP au démarrage ou à l'ouverture de session (tâche `Automatic-Device-Join`). Il est dans la partition de **configuration** parce qu'elle est répliquée dans **toute la forêt** : un seul objet suffit pour tous les domaines de la forêt. C'est aussi pourquoi l'écrire demande un administrateur de l'entreprise.

**Q2.** Un poste joint hybride s'authentifie auprès d'Entra ID avec un certificat que le **poste** a créé, et Entra ID doit savoir que ce poste existe dans l'AD et lui appartient. C'est Entra Connect qui fait le lien : il synchronise l'objet ordinateur, avec son certificat (`userCertificate`), vers Entra ID ; à la tentative suivante, le poste termine l'inscription (d'où l'état **En attente** entre les deux). Un poste joint à Entra ID seulement s'inscrit directement auprès d'Entra ID avec le compte de l'utilisateur, sans AD ni synchronisation. Les `LOR-PC0x` sont de simples objets dans l'AD, sans machine derrière : ils n'ont jamais écrit de certificat. Entra Connect ne synchronise que les ordinateurs qui ont un `userCertificate` valide (règle de synchronisation des appareils) : il n'y a rien à inscrire pour eux. C'est une bonne chose : pas d'appareils fantômes.

**Q3.**
- `Workplace` : **inscrit** (Microsoft Entra registered) ; l'appareil appartient à l'utilisateur (BYOD), on se connecte avec un compte personnel ou local, et on y ajoute un compte professionnel. Pour Brumea : le téléphone personnel du comptable (via Outlook mobile ou Authenticator, gestion des applications Intune sans enrôlement).
- `AzureAd` : **joint** à Microsoft Entra ; l'appareil appartient à l'entreprise, on ouvre la session Windows avec le compte Entra ID, il n'a pas besoin de l'AD. Pour Brumea : les nouveaux portables des associés, gérés par Intune (Autopilot), qui travaillent souvent hors du bureau.
- `ServerAd` : **joint hybride** ; joint à l'AD et inscrit dans Entra ID. Pour Brumea : les postes fixes existants des cabinets, qui ont besoin des GPO et des partages de l'AD.

**Q4.** **Désactiver** : l'appareil reste dans l'annuaire, avec son historique et ses clés BitLocker, mais il ne peut plus obtenir de jetons d'appareil : son PRT est refusé, les politiques d'accès conditionnel qui exigent un appareil joint ou conforme échouent, les connexions SSO depuis cet appareil s'arrêtent. C'est réversible. **Supprimer** : l'objet disparaît, avec les **clés de récupération BitLocker** stockées dans Entra ID : on ne pourrait plus déchiffrer le disque s'il était retrouvé. On désactive d'abord, on supprime bien plus tard.

Ce que la désactivation n'empêche pas : l'accès aux **données déjà sur le disque** (si le disque n'est pas chiffré), les sessions déjà ouvertes dans les applications jusqu'à l'expiration de leurs jetons, l'ouverture de session Windows avec des identifiants en cache. Il faut aussi **réinitialiser le mot de passe** de Gwenaëlle et **révoquer ses sessions** (`Revoke-MgUserSignInSession`). Pour répondre aux trois questions d'Inès : chiffrement BitLocker avec la clé sauvegardée dans Entra ID (était-il chiffré ?), Intune pour l'effacement à distance (peut-on l'empêcher ?), et un inventaire régulier, notre script, pour les appareils fantômes (combien d'autres ?).

**Q5.** Non. Ce réglage ne concerne que la **jonction à Entra ID** faite par un utilisateur (Paramètres Windows, Autopilot). La jonction hybride est faite par le **poste** lui-même, avec son compte ordinateur, et elle est contrôlée par le SCP et l'étendue de synchronisation (ou le déploiement ciblé du TP 03). Refuser l'administration locale à celui qui joint : par défaut, Windows fait de lui un administrateur local de l'appareil. Un comptable administrateur de son poste peut désactiver l'antivirus, installer n'importe quel logiciel, lire les identifiants en mémoire. Les administrateurs locaux doivent être une liste maîtrisée (le rôle **Administrateur local de l'appareil joint à Microsoft Entra**, ou Intune), et le compte administrateur local intégré géré par **LAPS** (mot de passe unique par poste, changé automatiquement, sauvegardé dans Entra ID).

**Q6.** Pour ne pas écrire dans l'annuaire à chaque connexion, Entra ID ne met à jour `approximateLastSignInDateTime` qu'**au plus une fois tous les 14 jours** environ, quand l'appareil s'authentifie. La date peut donc avoir jusqu'à deux semaines de retard : un seuil de quelques jours n'a pas de sens. Proposition : désactiver au-delà de **90 jours** sans connexion, supprimer **90 jours** après la désactivation (après avoir vérifié les clés BitLocker), et pour les appareils joints hybrides, traiter les objets ordinateurs dans l'AD (sinon la synchronisation les recrée).

**Q7.** Avec Intune (licence Intune, comprise dans Microsoft 365 E3/E5 ou Business Premium) : **effacement à distance** (réinitialisation complète, ou seulement des données de Brumea), **verrouillage à distance**, **localisation** pour certains appareils, et surtout, en amont : **imposer BitLocker** et sauvegarder la clé, imposer un code PIN, un pare-feu, un antivirus à jour. Intune évalue la **conformité** de l'appareil ; l'accès conditionnel `CA005-Appareil-Conforme-ou-Joint-Hybride-Paie` (TP 07) exigera, pour accéder aux applications du service Paie, un appareil **conforme** (Intune) **ou** joint hybride. Un portable non conforme ou désactivé n'y accèdera plus.

**Q8.** Le PRT (Primary Refresh Token) est un jeton délivré par Entra ID à l'ouverture de session Windows, sur un appareil joint ou joint hybride, pour un utilisateur **qui existe dans Entra ID** (d'où son absence pour `BRUMEA\Administrateur`, compte non synchronisé). Il est lié à l'appareil (protégé par le TPM) et contient l'identité de l'utilisateur et de l'appareil. Il donne l'**authentification unique** : Outlook, Teams, Edge et Brumea Dossiers (TP 10) obtiennent leurs jetons sans redemander de mot de passe ; il porte l'information « appareil joint hybride » pour l'accès conditionnel ; et si l'ouverture de session Windows a été faite avec Windows Hello, il satisfait la MFA.

## Le script corrigé

```powershell
$appareils = Get-MgDevice -All -Property Id, DeviceId, DisplayName, OperatingSystem, OperatingSystemVersion, TrustType,
    AccountEnabled, ApproximateLastSignInDateTime, RegistrationDateTime, OnPremisesSyncEnabled
…
if ($derniere -and $derniere -ge $limite) { continue }
…
Update-MgDevice -DeviceId $i.Id -AccountEnabled:$false
```

`-DeviceId` de `Update-MgDevice` attend l'**Id** de l'objet (objectId), pas la propriété `DeviceId` de l'appareil (l'identifiant que Windows affiche dans `dsregcmd`) : c'est une confusion fréquente.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| L'assistant n'affiche pas **Configurer les options d'appareil** | page **Tâches supplémentaires** pas atteinte | **Configurer**, puis **Tâches supplémentaires** |
| **Configuration du SCP** : erreur de droits | compte non administrateur de l'entreprise | `BRUMEA\Administrateur` |
| `Get-ADObject` : objet introuvable | assistant pas terminé, ou réplication | relancer l'assistant ; attendre une minute |
| `userCertificate` reste à 0 | tâche pas exécutée en administrateur, ou poste qui ne voit pas le SCP | invite de commandes **administrateur** ; `dsregcmd /status /debug` ; Observateur d'événements, **Microsoft > Windows > User Device Registration > Admin** |
| PC01 n'apparaît pas dans Entra ID | PC01 hors de l'étendue d'Entra Connect | vérifier que `OU=Postes` est cochée (TP 04) ; cycle delta |
| `AzureAdJoined : NO` après la seconde tâche | cycle delta pas terminé, ou délai | attendre 2 min, relancer la tâche ; en dernier recours, redémarrer PC01 |
| Événement 204 ou 304 dans **User Device Registration** | poste qui ne joint pas `login.microsoftonline.com` ou `enterpriseregistration.windows.net` | test : `Test-NetConnection enterpriseregistration.windows.net -Port 443` sur PC01 ; proxy |
| `New-MgDevice` : `Insufficient privileges` | scope `Directory.AccessAsUser.All` manquant | reconnexion avec le bloc du point de départ |
| `New-MgDevice` : `Invalid value specified for property 'alternativeSecurityIds'` | clé mal formée | recopier la commande telle quelle (tableau de hachages, `Key` en octets) |
| Le script classe tous les appareils en « jamais », ou sans type | `-Property` oublié : `ApproximateLastSignInDateTime` et `TrustType` ne sont pas renvoyés par défaut | demander les attributs avec `-Property` |

## Bonus

Un appareil inscrit (`Workplace`) a un **propriétaire** (l'utilisateur qui l'a inscrit) ; un appareil joint hybride n'en a pas, il appartient à l'organisation. Avec `m.riou`, `dsregcmd /status` montre `AzureAdPrt : YES` et la date `AzureAdPrtUpdateTime` : c'est le PRT qui évite la saisie du mot de passe dans Edge.
