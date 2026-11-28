# TP 06 – MFA et méthodes d'authentification

| Durée | Branche | Correction |
|-------|---------|------------|
| 95 min (jour 3 : 65 min de 9h40 à 10h45, pause, puis 30 min de 11h00 à 11h30) | `tp-06-mfa` | `solutions/06-mfa/` (`README.md` et `scripts/rapport-methodes.ps1`) |

## L'incident

> Mercredi, 8h. Un comptable de Vannes raconte au support qu'il a reçu « une avalanche de notifications » sur son téléphone, vers 3h du matin. Il en a validé une pour que ça s'arrête. Le journal de connexion en montre 14, depuis l'étranger. Le même jour, Inès découvre qu'une assistante a pour mot de passe `Brumea2026!` : « Je croyais que les mots de passe trop simples étaient refusés ? »

## Objectifs

- Lire et régler la **stratégie des méthodes d'authentification** : Microsoft Authenticator (correspondance de nombres, contexte), clé d'accès (passkey, FIDO2), SMS limité à un groupe.
- Migrer les anciennes stratégies (MFA par utilisateur et SSPR) vers la stratégie des méthodes.
- Délivrer un **passe d'accès temporaire** (TAP) et inscrire une clé d'accès dans Microsoft Authenticator.
- Configurer la protection par mot de passe : liste personnalisée et verrouillage intelligent ; comprendre la limite côté AD.
- Écrire `scripts/rapport-methodes.ps1`.

## Point de départ

Sur **SRV01**, dans **PowerShell 7** :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-06-mfa
```

```powershell
$NN      = "01"                           # votre numéro de participant
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"   # le domaine vérifié au TP 01 (ou $Tenant)
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "Policy.Read.All", "Policy.ReadWrite.AuthenticationMethod", "UserAuthenticationMethod.ReadWrite.All", "AuditLog.Read.All", "Group.ReadWrite.All", "User.Read.All"
```

**Résultat attendu** : le prompt revient sans erreur.

Il vous faut votre téléphone avec **Microsoft Authenticator** (déjà utilisé pour `admin` et Léa Corre). La sécurité par défaut est toujours **activée** (TP 01) : elle impose la MFA, la stratégie des méthodes dit **avec quelles méthodes**.

## Étape 1 – L'état des lieux (10 min)

<https://entra.microsoft.com>, **Protection > Méthodes d'authentification > Stratégies**. Notez, pour chaque méthode (Clé d'accès (FIDO2), Microsoft Authenticator, SMS, Passe d'accès temporaire, Jetons OATH logiciels, Appel vocal, OTP par e-mail, Authentification basée sur un certificat…), si elle est **Activée** et pour qui.

```powershell
$politique = Get-MgPolicyAuthenticationMethodPolicy
$politique | Select-Object PolicyMigrationState, @{ n = "Rappel inscription"; e = { $_.RegistrationEnforcement.AuthenticationMethodsRegistrationCampaign.State } }
$politique.AuthenticationMethodConfigurations | Select-Object Id, State | Format-Table -AutoSize
```

**Résultat attendu** : `PolicyMigrationState` = `preMigration` ou `migrationInProgress` (ou déjà `migrationComplete` si Microsoft a migré le tenant d'office) ; une ligne par méthode, `enabled` ou `disabled`.

Regardez ensuite l'ancienne stratégie : **Identité > Utilisateurs > Tous les utilisateurs**, bouton **Authentification multifacteur par utilisateur**. Tous les comptes sont en **Désactivé** (la sécurité par défaut ne passe pas par là). Ouvrez l'onglet **Paramètres du service** : relevez les **options de vérification** cochées (appel, SMS, notification, code). Ce sont les méthodes « héritées » de la MFA ; celles de SSPR sont celles du TP 02.

**Q1** – Il existe trois endroits où l'on dit quelles méthodes sont autorisées : la stratégie des méthodes, les paramètres du service MFA, et SSPR. Lequel l'emporte aujourd'hui, et pourquoi Microsoft veut-il n'en garder qu'un ?

## Étape 2 – Microsoft Authenticator : nombres et contexte (12 min)

**Stratégies > Microsoft Authenticator**. Onglet **Activer et cibler** : **Activer** ; **Inclure** : **Tous les utilisateurs**, **Mode d'authentification** : **N'importe lequel** (notification et sans mot de passe).

Onglet **Configurer** :

| Paramètre | État | Cible |
|-----------|------|-------|
| Autoriser l'utilisation de Microsoft Authenticator OTP | **Oui** | |
| Afficher le nom de l'application dans les notifications push et sans mot de passe | **Activé** | Tous les utilisateurs |
| Afficher l'emplacement géographique dans les notifications push et sans mot de passe | **Activé** | Tous les utilisateurs |

La **correspondance de nombres** n'apparaît plus : elle est imposée à tous depuis 2023. **Enregistrer**.

```powershell
$auth = Get-MgPolicyAuthenticationMethodPolicyAuthenticationMethodConfiguration -AuthenticationMethodConfigurationId MicrosoftAuthenticator
$auth.State
$auth.AdditionalProperties.featureSettings | ConvertTo-Json -Depth 5
```

**Résultat attendu** : `enabled`, puis `displayAppInformationRequiredState` et `displayLocationInformationRequiredState` avec `"state": "enabled"` ; `numberMatchingRequiredState` en `enabled` (ou `default`, qui vaut activé).

**Q2** – Expliquez à Gwenaëlle comment la correspondance de nombres et le contexte géographique auraient arrêté l'attaque de 3h du matin. Qu'est-ce que l'attaquant avait déjà, avant d'envoyer les notifications ?

## Étape 3 – La clé d'accès (passkey, FIDO2) (8 min)

**Stratégies > Clé d'accès (FIDO2)**. **Activer et cibler** : **Activer**, **Inclure** : **Tous les utilisateurs**. **Configurer** :

| Paramètre | Valeur |
|-----------|--------|
| Autoriser la configuration en libre-service | **Oui** |
| Appliquer l'attestation | **Non** |
| Appliquer les restrictions de clés | **Non** |

**Enregistrer**.

> Le portail évolue : si vous voyez des **profils de clé d'accès** plutôt que ces trois réglages, gardez le profil par défaut, cible **Tous les utilisateurs**, et vérifiez que les clés d'accès dans Microsoft Authenticator sont autorisées.

**Q3** – Clé de sécurité FIDO2, clé d'accès dans Microsoft Authenticator, Windows Hello Entreprise : qu'ont-elles en commun, et pourquoi les dit-on **résistantes à l'hameçonnage**, contrairement à une notification Authenticator ?

## Étape 4 – SMS et appel : seulement par exception (8 min)

Nathan Guéguen, technicien support, n'a pas de smartphone professionnel : il gardera le SMS. Créez le groupe d'exception :

```powershell
$sms = New-MgGroup -DisplayName "SG-MFA-SMS-Exception" -Description "Exception : MFA par SMS autorisée (pas de smartphone professionnel)" `
    -MailNickname "sg-mfa-sms-exception" -SecurityEnabled -MailEnabled:$false
$nathan = Get-MgUser -UserId "n.gueguen@$Domaine"
New-MgGroupMember -GroupId $sms.Id -DirectoryObjectId $nathan.Id
(Get-MgGroupMember -GroupId $sms.Id).AdditionalProperties.displayName
```

**Résultat attendu** : `Nathan Guéguen`.

Dans le portail :
- **Stratégies > SMS** : **Activer**, **Inclure** : **Sélectionner des groupes** > `SG-MFA-SMS-Exception` (retirez **Tous les utilisateurs** s'il y était). Dans la ligne du groupe, **Utiliser pour la connexion** : **Non** (le SMS reste un second facteur, pas un identifiant). **Enregistrer**.
- **Stratégies > Appel vocal** : **Désactiver** (s'il est activé). **Enregistrer**.
- **Stratégies > OTP par e-mail** : **Activer**, **Inclure** : `SG-SSPR-Pilote`. **Enregistrer**. C'est la méthode « E-mail » de SSPR (TP 02) : sans elle, la migration de l'étape 5 la retirerait aux utilisateurs du pilote.

**Q4** – Pourquoi le SMS est-il considéré comme une méthode faible ? Pourquoi ne pas le supprimer complètement, et comment éviter que l'exception devienne permanente ?

## Étape 5 – Migrer les anciennes stratégies (12 min)

Avant de migrer, vérifiez que chaque méthode utilisée par l'ancienne MFA et par SSPR a son équivalent dans la stratégie des méthodes :

| Ancienne méthode | Où | Équivalent dans la stratégie des méthodes |
|------------------|----|-------------------------------------------|
| Notification via l'application mobile, code de vérification | MFA et SSPR | Microsoft Authenticator (OTP autorisé) |
| SMS vers le téléphone, appel | MFA et SSPR | SMS (groupe d'exception), Appel vocal (désactivé) |
| E-mail | SSPR | OTP par e-mail (`SG-SSPR-Pilote`) |
| Questions de sécurité | SSPR | aucune (on ne les a pas activées au TP 02) |

**Stratégies**, en haut : **Gérer la migration**. Choisissez **Migration terminée**, puis **Enregistrer**.

```powershell
(Get-MgPolicyAuthenticationMethodPolicy).PolicyMigrationState
```

**Résultat attendu** : `migrationComplete`. Désormais, **seule** la stratégie des méthodes compte, pour la MFA comme pour SSPR : les options de vérification des paramètres du service MFA et les méthodes de la page SSPR sont ignorées.

État de la MFA par utilisateur de quelques comptes (module Beta, installé sur SRV01) :

```powershell
Import-Module Microsoft.Graph.Beta.Identity.SignIns
foreach ($u in "admin@$Tenant", "stagiaire.it@$Tenant", "y.morvan@$Domaine") {
    "{0,-45} {1}" -f $u, (Get-MgBetaUserAuthenticationRequirement -UserId $u).PerUserMfaState
}
```

**Résultat attendu** : `disabled` pour les trois. On ne l'activera jamais : la MFA passera par l'accès conditionnel (TP 07).

> **Piège – la MFA par utilisateur.** L'activer (`enforced`) sur un compte impose la MFA à **toutes** ses connexions, sans exception possible, en plus de l'accès conditionnel. C'est la source classique des comptes de service ou de secours bloqués. Si vous la trouvez activée chez un client, planifiez son remplacement par l'accès conditionnel.

**Q5** – MFA par utilisateur, sécurité par défaut, accès conditionnel : comparez-les en une ligne chacun. Pourquoi Brumea passera-t-elle à l'accès conditionnel au TP 07 ?

## Étape 6 – Un passe d'accès temporaire pour Yannick, et sa clé d'accès (15 min)

Yannick Morvan (synchronisé depuis l'AD au TP 04) n'a encore aucune méthode. Plutôt que lui envoyer un mot de passe, Inès lui délivre un **passe d'accès temporaire** (TAP).

**Stratégies > Passe d'accès temporaire** : **Activer**, **Inclure** : **Tous les utilisateurs**. **Configurer** : **Durée de vie minimale** 1 heure, **Durée de vie maximale** 8 heures, **Durée de vie par défaut** 1 heure, **Utilisation unique** **Non**, **Longueur** 8. **Enregistrer**.

```powershell
$tap = New-MgUserAuthenticationTemporaryAccessPassMethod -UserId "y.morvan@$Domaine" -LifetimeInMinutes 60 -IsUsableOnce:$false
$tap | Select-Object TemporaryAccessPass, LifetimeInMinutes, StartDateTime, IsUsable, MethodUsabilityReason
```

**Résultat attendu** : un `TemporaryAccessPass` de 8 caractères (notez-le), `LifetimeInMinutes` = 60, `IsUsable` = `True`, `MethodUsabilityReason` = `EnabledByPolicy`. Le TAP n'est affiché **qu'une fois**.

**Inscrire Authenticator avec le TAP.** Fenêtre **InPrivate** d'Edge, <https://aka.ms/mysecurityinfo>, `y.morvan@brumeaNN.<domaine-du-lab>`. Entra ID demande le **passe d'accès temporaire** (pas le mot de passe) : saisissez-le.

**Résultat attendu** : la page **Informations de sécurité** de Yannick (ou l'assistant **Protéger votre compte**). **+ Ajouter une méthode de connexion** > **Microsoft Authenticator** : ajoutez le compte professionnel dans l'application de votre téléphone (QR code), validez la notification de test (saisissez le nombre affiché).

**Créer la clé d'accès.** Sur votre téléphone, dans Microsoft Authenticator, ouvrez le compte de Yannick Morvan, puis **Créer une clé d'accès** (ou **Configurer une clé d'accès**). L'application vous demande de vous authentifier : utilisez le TAP si elle le propose, sinon la notification. Validez avec le déverrouillage du téléphone (visage, empreinte, code).

> Selon la version de l'application, la création se lance aussi depuis la page **Informations de sécurité** : **+ Ajouter une méthode de connexion** > **Clé d'accès dans Microsoft Authenticator**. Ce parcours affiche un QR code et utilise le **Bluetooth** entre le téléphone et l'ordinateur : il échoue depuis une VM sans Bluetooth comme SRV01. Passez alors par l'application, comme ci-dessus.

Actualisez **Informations de sécurité** dans la fenêtre InPrivate. **Résultat attendu** : trois méthodes : **Passe d'accès temporaire**, **Microsoft Authenticator** (notification), **Clé d'accès dans Microsoft Authenticator**. Fermez la fenêtre InPrivate.

**Q6** – Dans quels cas Brumea utilisera-t-elle un TAP ? Quels sont les risques d'un TAP, et comment les limiter ?

## Pause (10h45 – 11h00)

## Étape 7 – Tester (8 min)

**La notification.** Fenêtre **InPrivate** sur SRV01, <https://myaccount.microsoft.com>, `y.morvan@…` et son mot de passe AD (`Brumea-Lab-2026!`). Si Entra ID propose d'autres façons de se connecter, choisissez **Approuver une demande sur mon application Microsoft Authenticator**.

**Résultat attendu** : le navigateur affiche un nombre ; sur le téléphone, la notification indique l'**application** (« My Account » ou « Mon compte ») et une **carte avec un lieu** (celui de l'adresse IP de sortie du lab), et demande le nombre. Saisissez-le : la page Mon compte s'affiche. Fermez la fenêtre.

**La clé d'accès.** Sur votre **téléphone**, ouvrez le navigateur, <https://myaccount.microsoft.com>, puis **Options de connexion** > **Visage, empreinte digitale, code PIN ou clé de sécurité** (ou **Se connecter avec une clé d'accès**). Choisissez la clé de Yannick, déverrouillez.

**Résultat attendu** : connecté, **sans mot de passe ni notification**. Déconnectez-vous.

**Q7** – Le lieu affiché dans la notification est-il toujours juste ? Que doit faire Yannick s'il reçoit une notification qu'il n'a pas demandée ?

## Étape 8 – La protection par mot de passe (12 min)

**Protection > Méthodes d'authentification > Protection par mot de passe** :

| Section | Paramètre | Valeur |
|---------|-----------|--------|
| Verrouillage intelligent personnalisé | Seuil de verrouillage | **10** |
| | Durée de verrouillage en secondes | **60** |
| Mots de passe interdits personnalisés | Appliquer la liste personnalisée | **Oui** |
| | Liste des mots de passe interdits personnalisés | une ligne par mot : `Brumea`, `Brumea2026`, `Rennes`, `Lorient`, `Vannes`, `Quimper`, `Compta`, `Comptable`, `Bretagne`, `Fiscal` |
| Protection par mot de passe pour Windows Server Active Directory | Activer la protection par mot de passe sur Windows Server Active Directory | **Oui** |
| | Mode | **Audit** |

**Enregistrer**.

**Dans le cloud.** Fenêtre **InPrivate**, <https://myaccount.microsoft.com>, connectez-vous en **Léa Corre** (`l.corre@…`, le mot de passe choisi au TP 02, puis Authenticator). **Mot de passe** > **Modifier le mot de passe**. Ancien mot de passe, puis nouveau : `Brumea2026!`.

**Résultat attendu** : refusé, avec un message du type « Choisissez un mot de passe plus difficile à deviner ». Essayez `Lorient56!` : refusé aussi. Fermez la fenêtre sans changer le mot de passe (ou choisissez-en un vraiment solide, et notez-le).

> La liste personnalisée met quelques minutes à s'appliquer. Si `Brumea2026!` passe au premier essai, attendez 5 minutes et recommencez avec un autre compte de recrue.

**Dans l'AD.** Il n'y a pas d'agent de protection par mot de passe sur DC01 (c'est une évocation dans ce TP). Essayez la même chose pour Paul Tanguy, compte synchronisé :

```powershell
Set-ADAccountPassword p.tanguy -Reset -NewPassword (ConvertTo-SecureString "Brumea2026!" -AsPlainText -Force)
"accepté par l'AD"
```

**Résultat attendu** : `accepté par l'AD`. Deux minutes plus tard, la synchronisation du hachage l'envoie au cloud : Paul pourrait se connecter à Microsoft 365 avec `Brumea2026!`. C'est exactement l'incident d'Inès. Remettez son mot de passe du TP 04 :

```powershell
Set-ADAccountPassword p.tanguy -Reset -NewPassword (ConvertTo-SecureString "Saison-Fiscale-2026!" -AsPlainText -Force)
```

**Q8** – Pourquoi l'AD a-t-il accepté `Brumea2026!` alors que la liste est activée, et que faut-il installer pour que ce soit refusé ? Pourquoi a-t-on mis `Brumea2026` dans la liste, alors que `Brumea` y est déjà ?

## Étape 9 – Le rapport des méthodes (10 min)

Dans le portail : **Protection > Méthodes d'authentification > Détails de l'inscription des utilisateurs** (ou **Activité** > **Inscription**). Repérez Yannick, Léa et `stagiaire.it`.

```powershell
Copy-Item tp\06-mfa\rapport-methodes.ps1 scripts\
notepad scripts\rapport-methodes.ps1
```

Remplacez les `throw "TODO : …"`, puis :

```powershell
.\scripts\rapport-methodes.ps1
```

**Résultat attendu** : une ligne par compte membre ; `admin` et les recrues inscrites (Léa) en `MfaCapable` = `True` ; Yannick en `SansMotDePasse` = `True` (sa clé d'accès) ; puis la synthèse, avec une ligne rouge `Administrateurs SANS MFA : stagiaire.it@…` (il ne s'est jamais connecté). Les données peuvent avoir quelques minutes à quelques heures de retard : si Yannick n'apparaît pas encore comme sans mot de passe, relancez en fin de journée.

**Q9** – Que montre le rapport sur le compte `stagiaire.it` ? Pourquoi est-ce grave, et quel TP s'en occupera ?

## Questions de fin

**Q10** – Au TP 02, Léa a peut-être inscrit un numéro de téléphone (SMS) comme seconde méthode SSPR. Que se passe-t-il pour elle maintenant que le SMS est réservé à `SG-MFA-SMS-Exception` ? Comment le détecter pour toutes les recrues ?

**Q11** – Rédigez pour Inès les trois mesures prises aujourd'hui contre l'incident des 14 notifications et contre `Brumea2026!`, et la mesure qui reste à prendre.

## Fin du TP

Ne supprimez rien : la stratégie des méthodes (migrée), le groupe `SG-MFA-SMS-Exception`, la protection par mot de passe, les méthodes de Yannick et de Léa servent aux TP 07 (accès conditionnel), 08 (risques) et 11 (PIM). Le TAP de Yannick expire seul au bout d'une heure. Supprimez maintenant le fichier `recrues-mots-de-passe.csv` de vos Documents :

```powershell
Remove-Item (Join-Path ([Environment]::GetFolderPath("MyDocuments")) "recrues-mots-de-passe.csv")
```

## Bonus

- **Campagne d'inscription** : **Méthodes d'authentification > Paramètres > Campagne d'inscription** (ou **Inscription Microsoft Authenticator** selon la version) : **Activé**, nombre de reports autorisés 3, cible `SG-Comptables`. Les comptables seront invités à installer Authenticator à leur prochaine connexion.
- **Méthode préférée par le système** : **Méthodes d'authentification > Paramètres > Authentification multifacteur préférée par le système** : quel intérêt ?
- **Une clé FIDO2 physique** : si le formateur en a une, inscrivez-la pour Léa sur <https://aka.ms/mysecurityinfo> depuis votre poste (pas depuis la VM : il faut l'USB).
- Ajoutez à `rapport-methodes.ps1` la liste des comptes qui ont `mobilePhone` sans être dans `SG-MFA-SMS-Exception`.
