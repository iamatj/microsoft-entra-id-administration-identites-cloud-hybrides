# TP 10 – Applications et authentification unique

| Durée | Branche | Correction |
|-------|---------|------------|
| 95 min : 65 min (9h40 – 10h45), pause, puis 30 min (11h00 – 11h30) | `tp-10-applications-sso` | `solutions/10-applications-sso/` (`README.md` et `scripts/`) |

La pause coupe le TP après l'étape 6 : à 10h45, Brumea Dossiers est publiée et ses rôles sont affectés ; il reste à la configurer (étape 7).

## L'incident

> Jeudi, 8h30. Julien Martin, chef de mission à Rennes, chez un client à Saint-Brieuc : « Le VPN ne passe pas sur le Wi-Fi du client, et j'ai encore oublié mon mot de passe Dossiers. C'est le quatrième mot de passe de ma journée. » Yannick ouvre `app/comptes-locaux.json` : les mots de passe de l'intranet sont en clair, et celui de Sophie Daniel est `Vannes56`. Gwenaëlle tranche : « Un seul mot de passe, et Dossiers accessible depuis n'importe où, mais pas par n'importe qui. »

## Objectifs

- Distinguer **inscription d'application** et **application d'entreprise** (principal de service).
- Configurer l'authentification unique **SAML** avec une application de la galerie.
- Brancher une application maison en **OpenID Connect** : URI de redirection, secret, rôles d'application.
- Publier une application interne sur Internet sans ouvrir de port : **proxy d'application** et connecteur de réseau privé.
- Affecter les accès par groupe, et proposer un accès en **libre-service** avec approbation.

## Point de départ

Sur SRV01, ouvrez **PowerShell 7 en tant qu'administrateur** (clic droit > **Exécuter en tant qu'administrateur** : il faudra arrêter et relancer la tâche planifiée de l'application) :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-10-applications-sso
$NN      = "01"
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"
$Externe = "https://dossiers-brumea$NN.msappproxy.net"
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "Application.ReadWrite.All", "AppRoleAssignment.ReadWrite.All", `
    "Group.ReadWrite.All", "User.Read.All", "UserAuthenticationMethod.ReadWrite.All", "Directory.Read.All"
function Nouveau-Tap([string] $Upn) {
    $t = New-MgUserAuthenticationTemporaryAccessPassMethod -UserId $Upn -BodyParameter @{ lifetimeInMinutes = 60; isUsableOnce = $false }
    "$Upn  TAP : $($t.TemporaryAccessPass)"
}
Invoke-RestMethod http://srv01.brumea.local:8080/healthz
```

**Résultat attendu** : `etat : ok`, `version : 1.0.0`, `mode : local`.

`Nouveau-Tap` (TP 09) crée un passe d'accès temporaire d'une heure pour se connecter avec un compte de test sans lui inscrire de MFA. `tp/10-applications-sso/applications-secrets-expirants.ps1` est le squelette de l'étape 9.

## Étapes

### Étape 1 – L'état « avant » (5 min)

Dans Edge sur SRV01, ouvrez <http://srv01.brumea.local:8080/>, cliquez sur **Se connecter** : un formulaire local. Connectez-vous en `j.martin` / `Dossiers2019`, ouvrez **Dossiers**, puis **Se déconnecter**.

```powershell
Get-Content C:\formation\app\comptes-locaux.json
Get-Content C:\Brumea\dossiers\config.env
```

**Résultat attendu** : trois comptes avec leurs mots de passe en clair ; un `config.env` avec `CLIENT_ID=` vide (d'où le mode `local`).

**Q1** – Citez trois problèmes de ce mode « avant », du point de vue d'Inès (sécurité) et de Gwenaëlle (support).

### Étape 2 – SAML : Microsoft Entra SAML Toolkit (20 min)

Le **SAML Toolkit** est une petite application de test publiée par Microsoft dans la galerie : elle affiche ce qu'elle reçoit dans l'assertion SAML.

**Dans le Centre d'administration Microsoft Entra :**

1. **Identité** > **Applications** > **Applications d'entreprise** > **+ Nouvelle application**.
2. Recherchez `Microsoft Entra SAML Toolkit`, cliquez sur la vignette, gardez le nom, **Créer**. Attendez la page **Vue d'ensemble**.
3. **Authentification unique** > **SAML**.
4. Section **1 Configuration SAML de base** > **Modifier** :
   - **Identificateur (ID d'entité)** : `https://samltoolkit.azurewebsites.net` (cochez **Par défaut**) ;
   - **URL de réponse (URL Assertion Consumer Service)** : `https://samltoolkit.azurewebsites.net/SAML/Consume` ;
   - **URL de connexion** : `https://samltoolkit.azurewebsites.net/` ;
   - **Enregistrer**, puis fermez le volet.
5. Section **3 Certificats SAML** > **Certificat (Base64)** > **Télécharger** (fichier `Microsoft Entra SAML Toolkit.cer` dans **Téléchargements**).
6. Section **4 Configurer Microsoft Entra SAML Toolkit** : gardez la page ouverte, vous allez copier **URL de connexion**, **Identificateur Microsoft Entra** et **URL de déconnexion**.
7. Menu **Utilisateurs et groupes** > **+ Ajouter un utilisateur/groupe** > **Utilisateurs et groupes** > `SG-Comptables` > **Sélectionner** > **Attribuer**.

**Sur le site du Toolkit** (nouvel onglet) : <https://samltoolkit.azurewebsites.net/>

8. **Register** : une adresse de votre choix (par exemple `participant$NN@example.com`, elle n'est pas vérifiée) et un mot de passe **inventé pour l'occasion** (jamais un vrai). **Register**, puis **Log in** avec ce compte.
9. **SAML Configuration** > **Create** : collez **Login URL** (= URL de connexion), **Microsoft Entra Identifier**, **Logout URL**, et chargez le certificat `.cer` téléchargé. **Create**.
10. La page affiche deux valeurs propres à votre configuration : **SP Initiated Login URL** et **Assertion Consumer Service (ACS) URL**. Copiez-les.

**Retour dans Entra**, section **1 Configuration SAML de base** > **Modifier** : remplacez **URL de réponse** par l'**ACS URL** et **URL de connexion** par la **SP Initiated Login URL**. **Enregistrer**.

**Testez** :

```powershell
$Comptable = Get-MgGroupMember -GroupId (Get-MgGroup -Filter "displayName eq 'SG-Comptables'").Id -Top 1
$Comptable = Get-MgUser -UserId $Comptable.Id
Nouveau-Tap $Comptable.UserPrincipalName
```

Fenêtre InPrivate > <https://myapps.microsoft.com> > connexion avec cet UPN et le TAP > vignette **Microsoft Entra SAML Toolkit**. **Résultat attendu** : la page du Toolkit affiche les revendications reçues, dont `http://schemas.xmlsoap.org/ws/2005/05/identity/claims/name` = l'UPN de la recrue.

Puis, dans le portail (en `admin`), section **5 Tester l'authentification unique** > **Tester** > **Tester la connexion en tant qu'utilisateur actuel**. **Résultat attendu** : une erreur `AADSTS50105`.

**Q2** – Pourquoi `AADSTS50105` pour `admin` ? Dans un échange SAML, qui signe quoi, et que se passe-t-il le jour où le certificat de la section 3 expire ?

### Étape 3 – Le connecteur de réseau privé sur SRV01 (12 min)

Le **proxy d'application** publie une application interne sans ouvrir de port entrant : un **connecteur** installé dans le réseau de Brumea ouvre lui-même des connexions sortantes vers Microsoft.

> **Piège** : sur Windows Server, la **Configuration de sécurité renforcée d'Internet Explorer** bloque la fenêtre de connexion de l'installeur. Avant de commencer : **Gestionnaire de serveur** > **Serveur local** > **Configuration de sécurité renforcée d'Internet Explorer** > **Désactivé** pour les administrateurs > **OK**.

1. Dans Edge sur SRV01, Centre d'administration Microsoft Entra : **Identité** > **Applications** > **Applications d'entreprise** > **Proxy d'application** (libellé **Réseau privé** sur les portails récents ; à défaut, cherchez « Connecteurs de réseau privé » dans la zone de recherche).
2. **Télécharger le service de connecteur** (ou **Connecteurs de réseau privé** > **Télécharger le service de connecteur**) > **Accepter les conditions et télécharger**.
3. Lancez l'installeur téléchargé (`MicrosoftEntraPrivateNetworkConnectorInstaller.exe`), acceptez la licence, **Installer**.
4. La fenêtre de connexion s'ouvre : `admin@brumeaNN.onmicrosoft.com`, mot de passe, MFA. **Fermer** à la fin.

```powershell
Get-Service WAPCSvc, WAPCUpdaterSvc | Select-Object Name, Status, DisplayName
```

**Résultat attendu** : deux services `Running` (`Microsoft Entra private network connector` et son service de mise à jour).

Dans le portail, rechargez **Connecteurs de réseau privé** : groupe **Default**, connecteur `SRV01.brumea.local`, état **Actif** (une à deux minutes).

**Q3** – Quels flux réseau faut-il ouvrir sur le pare-feu de Brumea pour que le connecteur fonctionne ? Pourquoi est-ce plus sûr qu'une redirection du port 8080 depuis Internet ?

### Étape 4 – Publier Brumea Dossiers (8 min)

1. **Applications d'entreprise** > **+ Nouvelle application** > **+ Ajouter une application locale**.
2. Renseignez :

   | Champ | Valeur |
   |-------|--------|
   | **Nom** | `Brumea Dossiers` |
   | **URL interne** | `http://srv01.brumea.local:8080/` |
   | **URL externe** | préfixe `dossiers`, domaine `-brumeaNN.msappproxy.net` (liste déroulante) |
   | **Pré-authentification** | **Microsoft Entra ID** |
   | **Groupe de connecteurs** | **Default** |

3. Laissez les **Paramètres supplémentaires** par défaut (**Traduire les URL dans les en-têtes** : **Oui**). **+ Ajouter**.
4. La page **Proxy d'application** de l'application s'ouvre : vérifiez que l'URL externe est bien `https://dossiers-brumeaNN.msappproxy.net/`.

```powershell
$App = Get-MgApplication -Filter "displayName eq 'Brumea Dossiers'"
$Sp  = Get-MgServicePrincipal -Filter "appId eq '$($App.AppId)'"
$App | Select-Object DisplayName, AppId, Id
$Sp  | Select-Object DisplayName, AppId, Id, AppRoleAssignmentRequired
```

**Résultat attendu** : le même `AppId` sur les deux lignes, deux `Id` différents, `AppRoleAssignmentRequired` = `True`.

**Q4** – Que fait la **pré-authentification Microsoft Entra ID**, par rapport à **Passthrough** ? Pourquoi l'affichage de `$App` et `$Sp` montre-t-il deux objets ?

### Étape 5 – L'inscription d'application : redirection, rôles, secret (15 min)

Créer l'application locale a aussi créé son **inscription**. On y règle ce dont l'application a besoin pour OpenID Connect.

**Identité** > **Applications** > **Inscriptions d'applications** > onglet **Toutes les applications** > `Brumea Dossiers`.

**a. URI de redirection** – **Authentification** > plateforme **Web** : une URI existe déjà (`https://dossiers-brumeaNN.msappproxy.net/`, posée par le proxy). **Ajouter un URI** : `https://dossiers-brumeaNN.msappproxy.net/auth/callback` > **Enregistrer**.

> **Piège** : n'essayez pas `http://srv01.brumea.local:8080/auth/callback`. Entra ID refuse les URI de redirection en `http` sauf pour `localhost` : un code d'autorisation ne voyage qu'en HTTPS.

**b. Rôles d'application** – **Rôles d'application** > **+ Créer un rôle d'application**, deux fois :

| Nom d'affichage | Types de membres autorisés | Valeur | Description |
|-----------------|---------------------------|--------|-------------|
| `Lecteur des dossiers` | **Utilisateurs/Groupes** | `Dossiers.Lecture` | `Consulter les dossiers clients` |
| `Administrateur des dossiers` | **Utilisateurs/Groupes** | `Dossiers.Admin` | `Administrer l'intranet Dossiers` |

Laissez **Voulez-vous activer ce rôle d'application ?** coché > **Appliquer**. La **Valeur** doit être exacte : l'application compare `Dossiers.Lecture` et `Dossiers.Admin` à la revendication `roles` du jeton, à la majuscule près.

**c. Secret client** – **Certificats et secrets** > **Secrets client** > **+ Nouveau secret client** : description `config-env-SRV01`, expiration **180 jours (6 mois)** > **Ajouter**.

> **Piège** : la **Valeur** du secret ne s'affiche qu'une fois, maintenant. Copiez la colonne **Valeur** (pas **ID secret**) dans le Bloc-notes, sans l'enregistrer dans `C:\formation`. Si vous l'avez perdue : supprimez ce secret et créez-en un autre.

**d. Autorisations** – **Autorisations de l'API** : `User.Read` est déjà là. **+ Ajouter une autorisation** > **Microsoft Graph** > **Autorisations déléguées** > cochez `openid`, `profile`, `offline_access` > **Ajouter des autorisations**. Puis **Accorder un consentement d'administrateur pour Brumea…** > **Oui**. La colonne **État** passe à **Accordé**.

```powershell
$App = Get-MgApplication -ApplicationId $App.Id
$App.AppRoles | Select-Object DisplayName, Value, IsEnabled
$App.Web.RedirectUris
$App.PasswordCredentials | Select-Object DisplayName, EndDateTime, Hint
```

**Résultat attendu** : les deux rôles, les deux URI de redirection, un secret qui expire dans 180 jours (seuls ses premiers caractères, `Hint`, sont visibles : Entra ID ne rend jamais la valeur).

**Q5** – Pourquoi l'application a-t-elle besoin d'un secret, et quelles alternatives seraient plus sûres ? À quoi sert le consentement d'administrateur ?

### Étape 6 – Affecter les rôles (5 min)

**Applications d'entreprise** > `Brumea Dossiers` > **Utilisateurs et groupes** > **+ Ajouter un utilisateur/groupe** :
**Utilisateurs et groupes** : `SG-Comptables` ; **Sélectionner un rôle** : `Lecteur des dossiers` > **Attribuer**.

Yannick, lui, sera administrateur de l'intranet. En PowerShell :

```powershell
$Yannick = Get-MgUser -Filter "displayName eq 'Yannick Morvan'"
$RoleAdmin = $App.AppRoles | Where-Object Value -eq "Dossiers.Admin"
New-MgUserAppRoleAssignment -UserId $Yannick.Id -PrincipalId $Yannick.Id -ResourceId $Sp.Id -AppRoleId $RoleAdmin.Id |
    Select-Object PrincipalDisplayName, ResourceDisplayName
Get-MgServicePrincipalAppRoleAssignedTo -ServicePrincipalId $Sp.Id | Select-Object PrincipalDisplayName, PrincipalType, AppRoleId
```

**Résultat attendu** : `Yannick Morvan  Brumea Dossiers`, puis deux affectations : `SG-Comptables` (`Group`) et `Yannick Morvan` (`User`).

**Q6** – Pourquoi affecter un groupe plutôt que huit personnes ? Un membre d'un groupe imbriqué dans `SG-Comptables` aurait-il accès ?

> **10h45, pause.** Au retour, si la session PowerShell a été fermée : point de départ (variables, `Connect-MgGraph`, `Nouveau-Tap`), puis `$App = Get-MgApplication -Filter "displayName eq 'Brumea Dossiers'"` et `$Sp = Get-MgServicePrincipal -Filter "appId eq '$($App.AppId)'"`.

### Étape 7 – Configurer l'application et tester (10 min)

```powershell
$f = "C:\Brumea\dossiers\config.env"
Copy-Item $f "$f.avant-tp10"
$Secret = Read-Host "Collez la valeur du secret client"
$valeurs = [ordered]@{
    TENANT_ID     = (Get-MgContext).TenantId
    CLIENT_ID     = $App.AppId
    CLIENT_SECRET = $Secret
    REDIRECT_URI  = "$Externe/auth/callback"
}
$lignes = @(Get-Content $f | Where-Object { $_ -notmatch '^(TENANT_ID|CLIENT_ID|CLIENT_SECRET|REDIRECT_URI)=' })
$lignes + @($valeurs.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) | Set-Content $f -Encoding utf8
Get-Content $f | Where-Object { $_ -notmatch '^CLIENT_SECRET=' }
Stop-ScheduledTask BrumeaDossiers; Start-ScheduledTask BrumeaDossiers
Start-Sleep -Seconds 8
Invoke-RestMethod http://srv01.brumea.local:8080/healthz
```

**Résultat attendu** : le fichier avec `TENANT_ID`, `CLIENT_ID`, `REDIRECT_URI=https://dossiers-brumeaNN.msappproxy.net/auth/callback` (et `SECRET_KEY`, gardé), puis `mode : entra`.

> Les autres lignes de `config.env` (`SECRET_KEY`, commentaires) sont conservées : on ne remplace que les quatre clés. Si `healthz` ne répond pas, lancez l'application à la main pour voir l'erreur : `C:\Brumea\python\python.exe C:\formation\app\app.py` (Ctrl+C pour arrêter, puis `Start-ScheduledTask BrumeaDossiers`).

**Testez en Yannick** : `Nouveau-Tap $Yannick.UserPrincipalName`, puis fenêtre InPrivate > `https://dossiers-brumeaNN.msappproxy.net/` :

1. Le proxy demande la connexion Entra ID (UPN de Yannick, TAP). La page d'accueil de Brumea Dossiers s'affiche, « Vous n'êtes pas connecté ».
2. **Se connecter** : retour immédiat, sans nouvelle saisie. **Résultat attendu** : « Connecté en tant que Yannick Morvan », **Rôles** : `Dossiers.Admin`.
3. Ouvrez `/admin` : la configuration s'affiche, secret masqué (`***`). Ouvrez `/dossiers` : **Accès refusé (403)**. Ouvrez `/moi` : le JSON du jeton d'ID, avec `"roles": ["Dossiers.Admin"]`.

Fermez la fenêtre, puis **testez en comptable** (`Nouveau-Tap $Comptable.UserPrincipalName`, même URL, InPrivate) : `/dossiers` affiche les dossiers, `/admin` est refusé.

> À partir de maintenant, utilisez seulement l'URL externe : l'URL interne `http://srv01.brumea.local:8080/` vous renverrait vers l'URL externe après la connexion, et le cookie de session, marqué `Secure`, n'y est pas envoyé en `http`.

**Q7** – D'où vient la revendication `roles` du jeton ? Pourquoi Yannick est-il refusé sur `/dossiers`, et que faudrait-il faire pour qu'il y accède ?

### Étape 8 – Accès en libre-service, avec approbation (12 min)

Les nouveaux arrivants d'autres services demandent souvent l'accès à Dossiers. Plutôt que de passer par le support, ils le demanderont eux-mêmes ; Sophie Daniel approuve.

```powershell
$Lecteurs = New-MgGroup -DisplayName "SG-Dossiers-Lecteurs" -MailEnabled:$false -MailNickname "SG-Dossiers-Lecteurs" `
    -SecurityEnabled -Description "Accès à Brumea Dossiers obtenu en libre-service"
$Lecteurs | Select-Object DisplayName, Id
```

1. **Applications d'entreprise** > `Brumea Dossiers` > **Libre-service**.
2. **Autoriser les utilisateurs à demander l'accès à cette application ?** : **Oui**.
3. **À quel groupe les utilisateurs affectés doivent-ils être ajoutés ?** : `SG-Dossiers-Lecteurs`.
4. **Exiger une approbation avant d'accorder l'accès à cette application ?** : **Oui** ; **Qui est autorisé à approuver l'accès à cette application ?** : `Sophie Daniel`.
5. **À quel rôle les utilisateurs doivent-ils être affectés dans cette application ?** : `Lecteur des dossiers`. **Enregistrer**.

**Demande** : `Nouveau-Tap (Get-MgUser -Filter "displayName eq 'Loïc Jaouen'").UserPrincipalName`. InPrivate > <https://myapps.microsoft.com> en Loïc > **Ajouter des applications** (ou **Demander l'accès**, selon la version) > `Brumea Dossiers` > **Demander** (justification : `Bulletins des clients de Vannes`). Fermez la fenêtre.

**Approbation** : `Nouveau-Tap (Get-MgUser -Filter "displayName eq 'Sophie Daniel'").UserPrincipalName`. InPrivate > <https://myapps.microsoft.com> en Sophie > menu de son profil (initiales en haut à droite) > **Approbations** (ou **Demandes en attente**) > la demande de Loïc > **Approuver**.

```powershell
Get-MgGroupMember -GroupId $Lecteurs.Id | ForEach-Object { $_.AdditionalProperties.displayName }
```

**Résultat attendu** : `Loïc Jaouen` (une à deux minutes après l'approbation). Loïc peut maintenant ouvrir `/dossiers`.

> Sophie n'a pas de boîte aux lettres dans le lab : le courriel de notification ne part pas, il faut passer par My Apps. Si la rubrique d'approbation est introuvable dans votre version de My Apps, ajoutez Loïc au groupe à la main (`New-MgGroupMember -GroupId $Lecteurs.Id -DirectoryObjectId <id de Loïc>`) et notez-le pour le formateur.

**Q8** – Le libre-service ajoute Loïc à un groupe : qui le retirera quand il n'en aura plus besoin ? Quelle fonctionnalité d'Entra ID Governance fait mieux ?

### Étape 9 – Le script `applications-secrets-expirants.ps1` (8 min)

Un secret expiré, c'est une application qui tombe un lundi matin. Inès veut la liste de tout ce qui expire bientôt.

```powershell
Copy-Item tp\10-applications-sso\applications-secrets-expirants.ps1 scripts\
notepad scripts\applications-secrets-expirants.ps1
```

Complétez les deux `TODO` :

| TODO | À écrire |
|------|----------|
| 1 | Pour chaque application, une ligne par secret (`PasswordCredentials`) et par certificat (`KeyCredentials`) avec la fonction `Nouvelle-Ligne` fournie |
| 2 | Garder les lignes dont `JoursRestants` est inférieur ou égal à `$Jours` |

```powershell
.\scripts\applications-secrets-expirants.ps1
.\scripts\applications-secrets-expirants.ps1 -Jours 1200
```

**Résultat attendu** : avec le seuil par défaut (30 jours), « Aucun secret ni certificat n'expire dans les 30 jours ». Avec 1200 jours : le secret `config-env-SRV01` de **Brumea Dossiers** (environ 180 jours) et le certificat de signature SAML du **Microsoft Entra SAML Toolkit** (environ 3 ans), avec le type d'objet, la date d'expiration et le nombre de jours restants.

**Q9** – Pourquoi le certificat SAML est-il sur le **principal de service** et le secret sur l'**inscription d'application** ? Que faire, concrètement, 30 jours avant l'expiration du secret de Brumea Dossiers ?

## Questions de fin

10. OAuth 2.0, OpenID Connect, SAML : lequel sert à **autoriser** une application à appeler une API, lesquels à **authentifier** un utilisateur ? Lequel utilise Brumea Dossiers ?
11. Le TP 01 a interdit aux utilisateurs d'inscrire des applications. Quel autre réglage, dans **Applications d'entreprise** > **Consentement et autorisations**, protège contre une application malveillante qui demande « lire tous vos courriels » ?
12. Brumea Dossiers répond toujours sur `http://srv01.brumea.local:8080/` dans le réseau interne. Est-ce un problème ? Que proposeriez-vous ?

## Fin du TP

Ne supprimez rien : le TP 13 affecte le cabinet de Saint-Malo au SAML Toolkit, et Brumea Dossiers reste publiée. Gardez la valeur du secret dans le Bloc-notes jusqu'à la fin de la journée, puis fermez sans enregistrer : elle est dans `config.env`.

```powershell
Invoke-RestMethod "$Externe/healthz" -ErrorAction SilentlyContinue
Invoke-RestMethod http://srv01.brumea.local:8080/healthz
```

**Résultat attendu** : la première commande échoue ou renvoie une page de connexion (la pré-authentification protège même `/healthz`) ; la seconde renvoie `mode : entra`.

## Bonus

- **Applications d'entreprise** > **Consentement et autorisations** > **Paramètres de consentement de l'utilisateur** : choisissez **Autoriser le consentement de l'utilisateur pour les applications provenant d'éditeurs vérifiés, pour les autorisations sélectionnées**, puis activez le **flux de travail de demande de consentement administrateur** (**Paramètres de consentement d'administrateur**, réviseur : Inès Haddad).
- Remplacez `SECRET_KEY=change-moi` de `config.env` par une valeur aléatoire (`-join ((48..57) + (97..122) | Get-Random -Count 32 | ForEach-Object { [char]$_ })`) et relancez la tâche : que deviennent les sessions ouvertes ?
- Créez une stratégie d'accès conditionnel `CA009-Dossiers-Appareil-Joint` (rapport uniquement) qui exige un appareil joint hybride pour la seule ressource `Brumea Dossiers`, et testez-la avec What If.
- Dans l'inscription `Brumea Dossiers` > **Configuration du jeton** > **+ Ajouter une revendication de groupe** : que contient `/moi` ensuite ? Pourquoi les rôles d'application sont-ils préférables aux groupes pour l'autorisation ?
