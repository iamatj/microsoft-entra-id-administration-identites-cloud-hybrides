# Correction du TP 06 – MFA et méthodes d'authentification

Fichier corrigé : `solutions/06-mfa/scripts/rapport-methodes.ps1`, à copier à la racine dans `scripts/`. Pour comparer : `git diff --no-index solutions\06-mfa\scripts\rapport-methodes.ps1 scripts\rapport-methodes.ps1`.

État attendu en fin de TP :

| Méthode | État | Cible |
|---------|------|-------|
| Microsoft Authenticator | activé, nom de l'application et lieu affichés, OTP autorisé | tous les utilisateurs |
| Clé d'accès (FIDO2) | activé, libre-service | tous les utilisateurs |
| SMS | activé, pas pour la connexion | `SG-MFA-SMS-Exception` (Nathan Guéguen) |
| Appel vocal | désactivé | |
| OTP par e-mail | activé | `SG-SSPR-Pilote` |
| Passe d'accès temporaire | activé, 1 h par défaut, 8 h maximum | tous les utilisateurs |
| Migration | `migrationComplete` | |
| Protection par mot de passe | liste de 10 mots, seuil 10, 60 s ; AD en mode Audit | |

## Déroulé attendu

| Heure | Étape | Point de contrôle |
|-------|-------|-------------------|
| 9h40 | 1. État des lieux | état de migration lu, options de vérification héritées relevées |
| 9h50 | 2. Authenticator | `displayAppInformationRequiredState` et `displayLocationInformationRequiredState` activés |
| 10h02 | 3. Clé d'accès | stratégie FIDO2 activée |
| 10h10 | 4. SMS | groupe d'exception créé ; appel vocal désactivé ; OTP e-mail pour le pilote SSPR |
| 10h18 | 5. Migration | `migrationComplete` ; MFA par utilisateur `disabled` partout |
| 10h30 | 6. TAP et passkey | Yannick : Authenticator et clé d'accès inscrits |
| 10h45 | pause | |
| 11h00 | 7. Tests | nombre + lieu ; connexion par clé d'accès sur le téléphone |
| 11h08 | 8. Mots de passe | `Brumea2026!` refusé dans le cloud, accepté par l'AD |
| 11h20 | 9. Rapport | `stagiaire.it` signalé sans MFA |
| 11h30 | fin | théorie du chapitre 8 |

## Réponses

**Q1.** Tant que la migration n'est pas terminée, Entra ID **cumule** les trois : une méthode est utilisable pour la MFA si elle est autorisée dans la stratégie des méthodes **ou** dans les paramètres du service MFA ; pour SSPR, si elle l'est dans la stratégie des méthodes **ou** dans SSPR. Résultat : on désactive le SMS à un endroit, il reste actif à un autre, et personne ne sait vraiment ce qui est autorisé. La stratégie des méthodes est la seule qui permet de cibler des groupes, de régler finement (nombres, contexte, clés autorisées) et de gérer les méthodes modernes (clés d'accès, TAP). Microsoft a annoncé l'abandon de la gestion des méthodes dans les anciennes stratégies (septembre 2025) : la migration est obligatoire, et certains tenants ont été migrés d'office.

**Q2.** L'attaquant avait déjà le **mot de passe** du comptable (hameçonnage, fuite, mot de passe réutilisé) : la notification était le seul rempart. Il a misé sur la **fatigue** : 14 notifications à 3h du matin, jusqu'à ce que la victime valide pour avoir la paix. Avec la **correspondance de nombres**, valider ne suffit plus : il faut taper le nombre affiché sur l'écran de connexion, que la victime n'a pas sous les yeux. Avec le **contexte**, la notification affiche l'application demandée et une carte : « Connexion à Exchange Online depuis Lagos » à 3h du matin, quand on dort à Vannes, ne laisse pas de doute. Il reste à **changer le mot de passe** du comptable, et à signaler ce genre d'activité (bouton « Non, ce n'est pas moi », qui alimente Entra ID Protection, TP 08).

**Q3.** Toutes trois reposent sur une **paire de clés** : la clé privée reste dans l'appareil (clé USB, téléphone, TPM du PC) et ne sort jamais ; on la débloque localement (code PIN, biométrie) ; Entra ID vérifie une signature. Et la signature est **liée au nom du site** (l'origine `login.microsoftonline.com`) : un faux site de connexion, même parfaitement imité, reçoit une signature inutilisable. Un hameçonneur qui relaie en temps réel le mot de passe et la notification (attaque de l'homme du milieu, Evilginx) n'obtient rien. Une notification Authenticator, elle, ne sait pas sur quel site l'utilisateur est en train de taper son mot de passe. Différences : la clé FIDO2 est un objet à part (portable, achetée) ; la clé d'accès dans Authenticator est liée au téléphone ; Windows Hello est liée au PC.

**Q4.** Le SMS peut être intercepté (détournement de la carte SIM par l'opérateur, faille du réseau SS7, logiciel malveillant), il circule en clair, et il est aussi facile à relayer qu'un code par un faux site. Le supprimer complètement laisserait sans MFA les quelques salariés sans smartphone professionnel ; le SMS vaut mieux que rien. Pour que l'exception ne devienne pas permanente : un groupe dédié, nominatif, avec un propriétaire ; une date de fin (fourniture d'un téléphone ou d'une clé FIDO2) ; une **révision d'accès** régulière du groupe (TP 11) ; et le rapport du script pour repérer ceux qui ont un téléphone sans être dans le groupe.

**Q5.**
- **MFA par utilisateur** (ancienne) : un interrupteur par compte, MFA à chaque connexion ou presque, sans condition ni exception ; à abandonner.
- **Sécurité par défaut** : gratuite, pour tout le tenant, sans réglage ; MFA pour les administrateurs à chaque connexion, pour les autres quand c'est jugé nécessaire ; authentification héritée bloquée.
- **Accès conditionnel** (P1) : des politiques « si… alors… » (qui, quelle application, d'où, quel appareil, quel risque) ; exclusions possibles (comptes de secours), mode report-only pour tester.

Brumea passe à l'accès conditionnel pour répondre précisément à l'assureur : MFA partout mais compte de secours exclu, blocage des pays non autorisés, appareil conforme ou joint hybride pour la Paie, politiques de risque (TP 08). La sécurité par défaut ne sait rien de tout cela, et les deux ne peuvent pas coexister.

**Q6.** Usages : l'**arrivée** d'un salarié (inscrire directement une clé d'accès ou Windows Hello, sans jamais lui donner de mot de passe), la **perte du téléphone** (se réinscrire sans pouvoir faire la MFA), le passage au **sans mot de passe**, la récupération d'un compte après un incident. Risques : c'est un **identifiant complet** pendant sa durée de vie, qui satisfait la MFA ; s'il est intercepté (courriel, ticket de support, capture d'écran), l'attaquant inscrit ses propres méthodes. Pour limiter : durée courte (1 h), usage unique en production, transmission par un canal vérifié (de vive voix après vérification d'identité, au manager), journalisation (journal d'audit : `Admin registered security info`), et droit de créer un TAP réservé à quelques rôles (Administrateur de l'authentification).

**Q7.** Non : le lieu est déduit de l'**adresse IP** de la connexion. Avec un VPN, un proxy d'entreprise, une connexion mobile ou une base de géolocalisation imprécise, il peut être faux (Paris au lieu de Rennes, ou le pays du fournisseur VPN). Il donne un indice, pas une preuve. Si Yannick reçoit une notification qu'il n'a pas demandée : **ne pas la valider**, répondre **Non, ce n'est pas moi** (ce qui signale l'activité suspecte et la fait remonter dans Entra ID Protection), puis changer son mot de passe sans attendre et prévenir Inès : quelqu'un connaît son mot de passe.

**Q8.** La liste des mots de passe interdits n'est vérifiée que là où le mot de passe est **changé**. Un changement dans le cloud (Mon compte, SSPR) passe par Entra ID : refusé. Un changement dans l'AD (Ctrl+Alt+Suppr, console AD, `Set-ADAccountPassword`) passe par un contrôleur de domaine, qui ne connaît que la stratégie de mot de passe de l'AD (longueur, complexité) : accepté. Et la synchronisation envoie le hachage au cloud **sans** le vérifier. Pour que l'AD refuse, il faut installer **Microsoft Entra Password Protection** : un **agent DC** sur chaque contrôleur de domaine (il filtre les changements de mot de passe et nécessite un redémarrage du DC) et un **service proxy** sur un serveur membre (il télécharge la stratégie depuis le cloud), puis passer le mode de **Audit** à **Appliqué**.

Pour `Brumea2026` : Entra ID calcule un **score**. Le mot de passe est normalisé (minuscules, substitutions courantes comme `0` → `o`, `@` → `a`), puis chaque mot interdit trouvé vaut **1 point**, chaque caractère restant **1 point** ; il faut au moins **5 points**. `Brumea2026!` avec seulement `Brumea` dans la liste : `brumea` (1) + `2`, `0`, `2`, `6`, `!` (5) = 6 points, **accepté**. Avec `Brumea2026` dans la liste : `brumea2026` (1) + `!` (1) = 2 points, refusé. `Lorient56!` : `lorient` (1) + 3 = 4, refusé. La liste mondiale de Microsoft joue aussi, ce qui peut refuser des variantes sans qu'on les ait listées.

**Q9.** `stagiaire.it` est **administrateur général** (TP 00) et n'a **aucune méthode MFA** inscrite (il ne s'est jamais connecté depuis l'activation de la sécurité par défaut). Le premier qui connaît son mot de passe pourra, à la première connexion, inscrire **ses propres** méthodes MFA et prendre le contrôle de tout le tenant. Le TP 09 lui retire le rôle d'administrateur général ; le TP 11 rend les rôles éligibles (PIM) et exige la MFA à l'activation.

**Q10.** Depuis la migration, la page SSPR ne compte plus : seules les méthodes de la stratégie des méthodes sont utilisables. Le SMS n'étant autorisé que pour `SG-MFA-SMS-Exception`, Léa **ne peut plus** l'utiliser pour SSPR ni pour la MFA. Si sa seconde méthode était le SMS, elle n'a plus que Authenticator : SSPR, qui en exige 2, refusera la réinitialisation, et l'assistant lui demandera d'inscrire une autre méthode à sa prochaine connexion. Pour toutes les recrues : `rapport-methodes.ps1`, colonne `Telephone` (ou `MethodsRegistered` contient `mobilePhone`), croisée avec les membres du groupe d'exception (c'est le bonus).

**Q11.**
1. **Fatigue MFA** : correspondance de nombres et affichage de l'application et du lieu dans Authenticator, pour tous ; SMS et appel retirés sauf exception nominative.
2. **Méthodes modernes** : clés d'accès (FIDO2, dans Authenticator) autorisées, TAP pour l'inscription sans mot de passe ; stratégies anciennes migrées : une seule stratégie, lisible.
3. **Mots de passe faibles** : liste personnalisée (noms de Brumea, des villes, du métier) et verrouillage intelligent dans le cloud.

Reste à faire : installer **l'agent de protection par mot de passe sur les DC** et passer en mode Appliqué (sinon `Brumea2026!` reste possible via l'AD), et exiger la MFA par **accès conditionnel** (TP 07), avec des méthodes résistantes à l'hameçonnage pour les administrateurs.

## Le script corrigé

```powershell
$details = Get-MgReportAuthenticationMethodUserRegistrationDetail -All
…
Telephone      = [bool]($methodes | Where-Object { $telephone -contains $_ })
…
$adminsExposes = @($lignes | Where-Object { $_.Admin -and -not $_.MfaCapable })
```

`IsMfaRegistered` dit si l'utilisateur a inscrit au moins une méthode de MFA ; `IsMfaCapable`, s'il en a une **et** qu'elle est autorisée par la stratégie : depuis la migration, quelqu'un qui n'a que le SMS hors du groupe d'exception est inscrit mais pas capable. C'est `IsMfaCapable` qui compte pour l'assureur.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| `Get-MgPolicyAuthenticationMethodPolicy` : `Insufficient privileges` | scope `Policy.Read.All` manquant | reconnexion avec le bloc du point de départ |
| **Gérer la migration** absent | tenant déjà migré d'office (`migrationComplete`) | rien à faire ; lire l'étape et répondre aux questions |
| `featureSettings` vide | stratégie jamais enregistrée depuis le portail | enregistrer une fois l'onglet **Configurer** |
| `New-MgGroup` : `Another object with the same value for property mailNickname already exists` | groupe déjà créé (étape relancée) | `$sms = Get-MgGroup -Filter "displayName eq 'SG-MFA-SMS-Exception'"` |
| `Get-MgBetaUserAuthenticationRequirement` introuvable | module Beta absent, ou versions Beta et v1 différentes | `Install-Module Microsoft.Graph.Beta.Identity.SignIns -Scope CurrentUser -RequiredVersion (Get-Module Microsoft.Graph.Authentication -ListAvailable)[0].Version` ; sinon, sauter (lecture dans le portail) |
| `New-MgUserAuthenticationTemporaryAccessPassMethod` : `The user is not eligible` ou `Policy not enabled` | stratégie TAP pas encore enregistrée ou propagée | enregistrer, attendre 1 à 2 minutes |
| Yannick : on lui demande le mot de passe au lieu du TAP | autre compte, ou TAP expiré | vérifier l'UPN ; recréer un TAP |
| La création de la clé d'accès demande le Bluetooth | parcours depuis le navigateur de la VM | créer la clé depuis l'application Authenticator du téléphone |
| Le téléphone ne propose pas la clé d'accès | Android sans gestionnaire de clés d'accès configuré, ou iOS sans « Remplissage automatique : Authenticator » | Réglages du téléphone > Mots de passe > Options > activer Authenticator ; Android 14 ou plus |
| La notification n'affiche pas de carte | IP privée ou inconnue, ou stratégie pas encore propagée | normal dans certains labs ; le nom de l'application doit s'afficher |
| `Brumea2026!` accepté dans le cloud | liste pas encore propagée, ou changement fait par un administrateur (une réinitialisation par l'administrateur n'est pas contrôlée de la même façon) | attendre 5 min, tester par **Mon compte** avec le compte lui-même |
| `Set-ADAccountPassword` : `The password does not meet the length, complexity, or history requirement` | historique des mots de passe | choisir un autre mot de passe pour Paul, et le noter pour la suite |
| Le rapport ne montre pas Yannick ou ses méthodes | rapport mis à jour avec retard | relancer plus tard |

## Bonus

La campagne d'inscription relance les utilisateurs qui n'ont pas Authenticator, avec un nombre de reports limité. La **MFA préférée par le système** fait proposer d'abord la méthode la plus sûre que l'utilisateur possède (clé d'accès avant notification, notification avant SMS), au lieu de celle qu'il a choisie par habitude. Pour le bonus du script :

```powershell
$exception = @(Get-MgGroupMember -GroupId (Get-MgGroup -Filter "displayName eq 'SG-MFA-SMS-Exception'").Id -All | ForEach-Object { $_.AdditionalProperties.userPrincipalName })
$lignes | Where-Object { $_.Telephone -and $exception -notcontains $_.UPN } | Select-Object UPN, Methodes
```
