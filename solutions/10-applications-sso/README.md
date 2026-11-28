# Correction du TP 10 – Applications et authentification unique

Fichier corrigé : `solutions/10-applications-sso/scripts/applications-secrets-expirants.ps1` (à copier dans `scripts/`). `config.env` n'est jamais dans Git : il contient un secret. Son contenu attendu (valeurs du tenant d'exemple) :

```text
# Copier en C:\Brumea\dossiers\config.env (jamais dans Git)
# Laisser CLIENT_ID vide = mode « avant » (mots de passe locaux)
SECRET_KEY=change-moi
TENANT_ID=5b3c7e2a-1d4f-4c8b-9a6e-2f0d8c1b7e43
CLIENT_ID=9f1e4d2c-7b3a-4e8f-a5c6-0d2b1e9f8a74
CLIENT_SECRET=<valeur du secret, 40 caractères environ>
REDIRECT_URI=https://dossiers-brumea01.msappproxy.net/auth/callback
```

## Déroulé attendu

| Étape | Durée | État à la fin |
|-------|-------|---------------|
| 1 | 5 min | mode « avant » constaté |
| 2 | 20 min | SAML Toolkit configuré, affecté à `SG-Comptables`, testé par une recrue |
| 3 | 12 min | connecteur `SRV01` **Actif** |
| 4 | 8 min | Brumea Dossiers publiée sur `https://dossiers-brumeaNN.msappproxy.net/` |
| 5 | 15 min | URI `/auth/callback`, 2 rôles, 1 secret, consentement accordé |
| 6 | 5 min | `SG-Comptables` → Lecture, Yannick → Admin |
| pause | | |
| 7 | 10 min | `config.env` rempli, mode `entra`, tests Yannick et comptable |
| 8 | 12 min | `SG-Dossiers-Lecteurs`, libre-service approuvé par Sophie, Loïc membre |
| 9 | 8 min | `scripts/applications-secrets-expirants.ps1` fonctionne |

## Réponses

**Q1.** Sécurité : mots de passe en clair dans un fichier du dépôt (`comptes-locaux.json`), faibles (`Vannes56`) et jamais changés ; aucune MFA ; aucun journal centralisé de qui se connecte ; un salarié qui part garde son accès tant que quelqu'un ne pense pas à éditer le fichier ; l'application n'est protégée que par le VPN. Support : un mot de passe de plus à oublier, pas de libre-service (« appelez le 4242 »), comptes créés à la main. Usage : pas d'accès hors VPN.

**Q2.** `AADSTS50105` : l'application exige une affectation (**Affectation requise** = **Oui** dans **Propriétés**), et `admin` n'est ni affecté directement ni membre de `SG-Comptables`. Entra ID refuse avant même d'émettre l'assertion. En SAML, **Entra ID** (fournisseur d'identité) **signe l'assertion** (ou la réponse) avec la clé privée du certificat de la section 3 ; l'application (fournisseur de services) **vérifie** la signature avec le certificat public qu'on lui a chargé (le `.cer`). L'application peut aussi signer ses demandes, en option. À l'expiration du certificat, Entra ID signe avec un certificat expiré ou un nouveau que l'application ne connaît pas : plus personne ne se connecte. Il faut créer le nouveau certificat à l'avance (**Certificats SAML** > **Modifier** > **Nouveau certificat**), le charger dans l'application, puis l'**activer** dans Entra ID ; Entra ID envoie des courriels de notification (adresse configurable dans la même section) 60, 30 et 7 jours avant.

**Q3.** Uniquement des flux **sortants** depuis SRV01 : HTTPS (443) et HTTP (80, listes de révocation de certificats) vers les services Microsoft (`*.msappproxy.net`, `*.servicebus.windows.net`, `login.microsoftonline.com`, etc.). Aucun port entrant. Le connecteur ouvre des connexions sortantes et attend les requêtes des utilisateurs par ce canal. Une redirection du port 8080 exposerait directement l'application (et ses failles) à tout Internet, sans authentification préalable, sans TLS et sans protection contre le déni de service ; ici, seules les requêtes d'utilisateurs **déjà authentifiés** par Entra ID (et soumis à l'accès conditionnel) atteignent SRV01.

**Q4.** **Microsoft Entra ID** : le proxy exige une connexion Entra ID (MFA, accès conditionnel, affectation) **avant** de transmettre la moindre requête à l'application interne : un anonyme n'atteint jamais SRV01. **Passthrough** : le proxy transmet tout, l'application doit s'authentifier elle-même ; utile pour une API ou une application qui gère déjà OIDC, mais l'application est alors exposée. Deux objets : l'**inscription d'application** (`application`, `$App`) est la définition, unique, dans le tenant propriétaire (URI de redirection, rôles, secrets) ; l'**application d'entreprise** (`servicePrincipal`, `$Sp`) est son instance dans **ce** tenant (affectations, consentements, SSO, proxy). Même `AppId` (l'identifiant client), `Id` d'objet différents. Une application multilocataire a une inscription dans le tenant de l'éditeur et un principal de service dans chaque tenant client : c'est le cas du SAML Toolkit, dont l'inscription n'est pas chez vous.

**Q5.** L'application est un **client confidentiel** : elle échange côté serveur le code d'autorisation contre des jetons, et doit prouver son identité à Entra ID ; sinon n'importe qui ayant intercepté un code pourrait l'échanger. Alternatives plus sûres : un **certificat** (clé privée dans le magasin de SRV01, non exportable) ; mieux, une **identité managée** ou des **informations d'identification fédérées** quand l'application tourne dans Azure ou dans un service qui émet des jetons (GitHub Actions, Kubernetes). Le secret doit en tout cas être stocké hors de Git et renouvelé avant expiration (étape 9). Le **consentement d'administrateur** accorde, au nom de toute l'organisation, les autorisations demandées (`User.Read`, `openid`, `profile`, `offline_access`) : sans lui, chaque utilisateur verrait une page de consentement, ou serait bloqué (« Approbation administrateur requise ») si le consentement utilisateur est interdit.

**Q6.** Un groupe suit les arrivées et départs sans toucher à l'application : la recrue de mars ajoutée à `SG-Comptables` obtient l'accès, celle qui part le perd ; huit affectations individuelles, c'est huit oublis possibles. L'affectation de groupes demande P1. Les groupes imbriqués ne sont **pas** pris en compte : seuls les membres **directs** du groupe affecté ont accès (et reçoivent le rôle). Les groupes dynamiques, eux, fonctionnent.

**Q7.** Entra ID ajoute la revendication `roles` au jeton d'ID (et aux jetons d'accès pour l'API de l'application) quand l'utilisateur, directement ou par un groupe, est **affecté à un rôle d'application** défini dans l'inscription. La valeur est la **Valeur** du rôle (`Dossiers.Admin`). Yannick n'a que `Dossiers.Admin` ; `/dossiers` exige `Dossiers.Lecture` et l'application ne déduit rien (c'est un choix de l'application : `exige_role` dans `app/app.py`). Pour qu'il y accède : lui affecter aussi `Lecteur des dossiers` (une seconde affectation), puis **se déconnecter et se reconnecter** : les rôles sont lus au moment de la connexion, dans le jeton.

**Q8.** Personne : le libre-service ajoute au groupe, mais rien ne retire. Loïc gardera l'accès après avoir changé de cabinet, jusqu'à une révision manuelle. La **gestion des droits d'utilisation** (*entitlement management*, Entra ID Governance) fait mieux : un **package d'accès** regroupe l'application, le rôle et le groupe, avec une politique de demande (qui peut demander, qui approuve, à plusieurs niveaux), une **date d'expiration** de l'accès et des **révisions d'accès** périodiques (TP 11). Microsoft oriente d'ailleurs le libre-service vers les packages d'accès.

**Q9.** Le certificat SAML sert à **signer** ce qu'Entra ID émet pour **ce** tenant : il appartient à l'instance locale de l'application, donc au principal de service (une application de galerie n'a pas d'inscription chez vous). Le secret client sert à l'application à **s'authentifier** auprès d'Entra ID : il fait partie de la définition de l'application, donc de l'inscription. 30 jours avant : créer un **second** secret (une application peut en avoir plusieurs, valables en même temps), le mettre dans `config.env`, relancer la tâche, vérifier une connexion, puis **supprimer l'ancien**. Aucune coupure. À automatiser : le script lancé chaque semaine par une tâche planifiée, avec envoi du résultat par courriel.

Résultat type avec `-Jours 1200` :

```text
=== Secrets et certificats : 2 au total, 2 expirent dans les 1200 jours ===
Application                   Objet                Type       Nom              Expiration           JoursRestants
-----------                   -----                ----       ---              ----------           -------------
Brumea Dossiers               Inscription          Secret     config-env-SRV01 27/05/2027 09:12:44            179
Microsoft Entra SAML Toolkit  Principal de service Certificat CN=Microsoft Az… 03/12/2029 09:31:02           1095
```

**10.** **OAuth 2.0** est un protocole d'**autorisation** : il délivre un jeton d'accès pour appeler une API au nom de l'utilisateur ou de l'application ; il ne dit pas qui est l'utilisateur. **OpenID Connect** ajoute à OAuth 2.0 l'**authentification** (le jeton d'ID, signé, avec les revendications de l'utilisateur). **SAML 2.0** fait aussi de l'authentification, en XML, pour les applications web plus anciennes. Brumea Dossiers utilise **OpenID Connect** (flux code d'autorisation, MSAL) ; le SAML Toolkit, **SAML**.

**11.** **Paramètres de consentement de l'utilisateur** : **Ne pas autoriser le consentement de l'utilisateur**, ou au plus **Autoriser le consentement pour les applications d'éditeurs vérifiés, pour les autorisations sélectionnées** (autorisations à faible impact). Avec le **flux de travail de demande de consentement administrateur**, l'utilisateur bloqué envoie une demande justifiée qu'un réviseur (Inès) accepte ou refuse. C'est la parade aux attaques par consentement illicite, qui ne volent pas de mot de passe et passent donc la MFA.

**12.** Oui : depuis le réseau interne (et le VPN), on atteint l'application sans passer par la pré-authentification ni par l'accès conditionnel. Certes, la connexion OIDC exige maintenant Entra ID, mais l'application elle-même (ses pages publiques, ses éventuelles failles) reste exposée à tout le réseau. Proposition : restreindre le port 8080 sur le pare-feu de SRV01 aux seules connexions locales (le connecteur est sur la même machine), par exemple `Set-NetFirewallRule -DisplayName "Brumea Dossiers 8080" -RemoteAddress 127.0.0.1` ; et faire écouter l'application sur `127.0.0.1` en changeant l'URL interne en `http://localhost:8080/`. Tout le monde, y compris au siège, passe alors par l'URL externe.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| Installeur du connecteur : fenêtre de connexion blanche ou « contenu bloqué » | Configuration de sécurité renforcée d'IE | la désactiver pour les administrateurs, relancer l'installeur |
| Connecteur **Inactif** | flux sortants filtrés, ou service arrêté | `Get-Service WAPCSvc` ; journal **Applications et services** > **Microsoft** > **Microsoft Entra private network** > **Connector** > **Admin** |
| `AADSTS50011` : l'URI de redirection ne correspond pas | `REDIRECT_URI` ≠ URI déclarée (barre oblique, `http`/`https`, `NN`) | comparer `Get-Content C:\Brumea\dossiers\config.env` et `$App.Web.RedirectUris` |
| `AADSTS7000215` : secret client non valide | copie de l'**ID secret** au lieu de la **Valeur**, ou espace en trop | nouveau secret, recopier la **Valeur** |
| `AADSTS50105` | utilisateur non affecté (ni lui, ni un groupe direct) | **Utilisateurs et groupes** de l'application |
| `AADSTS65001` ou page « Approbation administrateur requise » | consentement non accordé | **Autorisations de l'API** > **Accorder un consentement d'administrateur** |
| Rôles vides dans l'application | rôle affecté après la connexion, ou valeur de rôle mal saisie | se déconnecter (`/deconnexion`) et se reconnecter ; vérifier `$App.AppRoles.Value` |
| Boucle de connexion sur `http://srv01.brumea.local:8080/` | cookie `Secure` non envoyé en `http` | utiliser l'URL externe |
| `healthz` toujours en `mode : local` | tâche non relancée, ou PowerShell non administrateur | `Stop-ScheduledTask BrumeaDossiers; Start-ScheduledTask BrumeaDossiers` en administrateur |
| `Stop-ScheduledTask` : « Accès refusé » | PowerShell non lancé en administrateur | rouvrir `pwsh` en administrateur |
| Page « 502 » ou « Impossible d'accéder à l'application » via l'URL externe | application arrêtée, URL interne fausse | `Invoke-RestMethod http://srv01.brumea.local:8080/healthz` depuis SRV01 ; **Proxy d'application** > URL interne |
| SAML Toolkit : « Invalid signature » | certificat chargé d'une autre application, ou certificat renouvelé | retélécharger **Certificat (Base64)** et le recharger dans le Toolkit |
| Rubrique d'approbation introuvable dans My Apps | interface différente selon la version | ajouter Loïc au groupe à la main ; le formateur montre l'approbation |
