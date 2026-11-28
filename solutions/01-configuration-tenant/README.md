# Correction du TP 01 – Configurer le tenant

Fichier corrigé : `solutions/01-configuration-tenant/scripts/parametres-tenant.ps1`, à copier à la racine dans `scripts/`. Pour comparer : `git diff --no-index solutions\01-configuration-tenant\scripts\parametres-tenant.ps1 scripts\parametres-tenant.ps1`.

## Déroulé attendu

| Heure | Étape | Point de contrôle |
|-------|-------|-------------------|
| 11h20 | 1. Domaine | `New-MgDomain` fait, ligne TXT transmise au formateur |
| 11h32 | 2. Sécurité par défaut | `IsEnabled` = `True` |
| 11h40 | 3. Paramètres utilisateur | `AllowedToCreateApps` et `AllowedToCreateTenants` = `False` |
| 11h52 | 4. Collaboration externe | invitations réservées aux administrateurs, liste de domaines autorisés |
| 12h05 | 5. Script | `-Appliquer`, puis `OUI` partout |
| 12h20 | 6. Marque | logo, couleur et texte enregistrés |
| 12h30 | déjeuner | le formateur ajoute les TXT |
| 13h30 | 7. Domaine vérifié | `IsVerified` = `True`, `IsDefault` = `True`, marque visible en InPrivate |
| 13h45 | fin | théorie du chapitre 3 |

## Réponses

**Q1.** Seul celui qui contrôle la zone DNS d'un domaine peut y publier un enregistrement : c'est la preuve qu'on en est propriétaire. Sans cette preuve, n'importe quel tenant pourrait revendiquer `brumea.fr` et recevoir les connexions de ses salariés. `brumeaNN.onmicrosoft.com` est le domaine initial, créé avec le tenant : il garantit que le tenant a toujours un domaine routable et vérifié, quoi qu'il arrive au domaine personnalisé (expiration, erreur DNS). Il reste utilisé par les comptes de secours (TP 07) et dans certains noms techniques.

**Q2.** `.local` n'est pas un domaine public : personne ne peut le posséder ni publier d'enregistrement TXT pour lui. Entra ID refuse donc tout UPN en `@brumea.local`. Pour l'AD, il faudra ajouter un suffixe UPN routable (`brumeaNN.<domaine-du-lab>`) à la forêt et changer l'UPN des comptes avant de les synchroniser (TP 04). Sinon, ils arriveraient dans le cloud en `@brumeaNN.onmicrosoft.com`.

**Q3.** La sécurité par défaut : impose l'inscription à la MFA (Microsoft Authenticator) à tous dans les 14 jours ; exige la MFA des administrateurs à chaque connexion ; exige la MFA des utilisateurs quand c'est jugé nécessaire (nouvel appareil, nouvelle application) ; bloque l'authentification héritée (POP, IMAP, SMTP authentifié, anciens clients Office) ; protège les accès privilégiés (portail Azure, Azure CLI, PowerShell) par la MFA. Elle est gratuite et sans réglage : tout ou rien. On la désactive au TP 07 parce qu'elle est **incompatible avec l'accès conditionnel** (on ne peut pas créer de politique tant qu'elle est active) et qu'on veut des règles plus fines : exclure les comptes de secours, bloquer des pays, exiger un appareil conforme, passer en report-only avant d'activer.

**Q4.** Non. Le réglage cache seulement le Centre d'administration Microsoft Entra (et la partie Entra du portail Azure) aux non-administrateurs. L'annuaire reste lisible par Graph, Graph PowerShell, Azure CLI, Teams, Outlook… car tout utilisateur a, par défaut, le droit de lire les autres comptes (`AllowedToReadOtherUsers`). C'est de l'hygiène, pas une barrière de sécurité. Pour vraiment restreindre, il faudrait un accès conditionnel ciblant l'application « Windows Azure Service Management API » ou « Microsoft Graph Command Line Tools ».

**Q5.** Une application inscrite peut demander des autorisations (lire les courriels, les fichiers OneDrive) et les obtenir par simple consentement des utilisateurs : c'est le principe de l'**hameçonnage par consentement** (consent phishing). Elle peut aussi porter des secrets ou certificats oubliés, devenir une porte dérobée, ou être inscrite sous un nom trompeur (« Microsoft Security Update »). Au TP 10, on inscrira Brumea Dossiers en tant qu'administrateur, et on encadrera le consentement.

**Q6.** Avec « Seuls les utilisateurs affectés à des rôles d'administrateur spécifiques… », peuvent inviter : Administrateur général, Administrateur d'utilisateurs, et le rôle **Inviteur d'invités** (Guest Inviter). Pour Gwenaëlle : lui attribuer le rôle **Inviteur d'invités**, qui ne donne que ce droit. Et les invitations restent limitées aux domaines autorisés (`partenaire.example`).

**Q7.** `BlockMsolPowerShell` bloque l'accès des **utilisateurs non administrateurs** au service utilisé par l'ancien module MSOnline : même retiré, un vieux client ou un outil d'attaque pouvait s'en servir pour lire l'annuaire. C'est une recommandation de sécurité ancienne, gratuite. `AllowEmailVerifiedUsersToJoinOrganization` à `False` empêche l'**inscription en libre-service** par vérification d'adresse e-mail : sans cela, quelqu'un qui reçoit un courriel sur un domaine du tenant pourrait créer son propre compte (ancien mécanisme des tenants « non gérés » de Power BI ou de Microsoft Forms).

**Q8.** Tant que l'utilisateur n'a pas tapé son nom, la page de connexion ne sait pas à quel tenant il appartient : elle affiche la page Microsoft générique. Le domaine du nom d'utilisateur permet de trouver le tenant, donc sa marque. Pour l'afficher dès le début, on passe le tenant dans l'URL : `https://login.microsoftonline.com/brumeaNN.onmicrosoft.com/…`, `https://myapps.microsoft.com/brumeaNN.onmicrosoft.com`, ou une application Brumea qui redirige avec son tenant (TP 10). On peut aussi ajouter `?whr=brumeaNN.<domaine-du-lab>` ou `?domain_hint=…`.

**Q9.** Non : changer le domaine principal ne touche à aucun compte existant, il change seulement le suffixe proposé à la création. On change un UPN dans le portail (**Utilisateurs > le compte > Modifier les propriétés > Nom d'utilisateur principal**) ou avec `Update-MgUser -UserId stagiaire.it@$Tenant -UserPrincipalName "stagiaire.it@$Domaine"`. Il ne faut pas changer `julien.martin` : sa correspondance avec l'AD au TP 04 se fera par l'adresse de messagerie, et un nouvel UPN compliquerait l'analyse. Et `admin`, comme les futurs comptes de secours, reste en `onmicrosoft.com` : ils doivent fonctionner même si le domaine personnalisé ou la fédération tombe.

**Q10.**
- **Microsoft Graph PowerShell** : scripts, actions en masse, contrôles réguliers (nos scripts `scripts/*.ps1`).
- **Azure CLI** (`az ad …`, `az rest`) : depuis Linux ou une chaîne CI/CD, quand on gère aussi Azure.
- **Graph Explorer** ou l'**API REST Graph** : tester une requête, découvrir les objets.
- **Centre d'administration Microsoft 365** (<https://admin.microsoft.com>) : licences et comptes côté Microsoft 365, pour les équipes support.
- **Portail Azure** (<https://portal.azure.com>) : abonnements, RBAC Azure, identités managées (TP 02, TP 09).

## Le script corrigé

Les trois blocs à compléter :

```powershell
$politique = Get-MgPolicyAuthorizationPolicy | Select-Object -First 1
Conforme  = if ("$($actuel[$nom])" -eq "$($attendu[$nom])") { "OUI" } else { "NON" }
Update-MgPolicyAuthorizationPolicy `
    -AllowInvitesFrom $attendu.AllowInvitesFrom `
    -GuestUserRoleId $attendu.GuestUserRoleId `
    -AllowEmailVerifiedUsersToJoinOrganization:$attendu.AllowEmailVerifiedUsersToJoinOrganization `
    -BlockMsolPowerShell:$attendu.BlockMsolPowerShell `
    -DefaultUserRolePermissions $permissions
```

Points importants : on compare des textes (`"$(…)"`) parce que `GuestUserRoleId` est un GUID et les autres des booléens ; on renvoie **toutes** les permissions par défaut (`AllowedToCreateSecurityGroups`, `AllowedToReadOtherUsers`…), pas seulement les deux qu'on change, pour ne pas en remettre une à zéro par accident ; les paramètres booléens des cmdlets Graph sont des commutateurs : on écrit `-BlockMsolPowerShell:$true`, pas `-BlockMsolPowerShell $true`.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| `New-MgDomain` : `Domain already exists` | domaine déjà ajouté (par vous, ou dans un autre tenant) | `Get-MgDomain` ; s'il est dans un autre tenant, prévenir le formateur |
| `Confirm-MgDomain` : `Domain verification failed` | TXT absent, faux, ou pas encore propagé | `Resolve-DnsName $Domaine -Type TXT -Server 1.1.1.1` ; comparer avec `Get-MgDomainVerificationDnsRecord` |
| `Update-MgDomain -IsDefault` : erreur | domaine pas encore vérifié | vérifier d'abord |
| Le bouton **Gérer les paramètres de sécurité par défaut** est grisé ou refuse | une politique d'accès conditionnel existe déjà | il ne doit pas y en avoir à ce stade ; **Protection > Accès conditionnel > Stratégies**, prévenir le formateur |
| `admin` doit s'inscrire à Authenticator et n'a pas de téléphone | effet de la sécurité par défaut | **Ignorer pour le moment** (14 jours) ; demander au formateur |
| `Update-MgPolicyAuthorizationPolicy` : `Insufficient privileges` | scope `Policy.ReadWrite.Authorization` manquant | reconnexion avec le bloc du point de départ |
| `A parameter cannot be found that matches parameter name 'BlockMsolPowerShell'` | module Graph trop ancien | `Update-Module Microsoft.Graph` (ou passer `-BodyParameter @{ blockMsolPowerShell = $true }`) |
| `Unable to find type [System.Drawing.Bitmap]` | `Add-Type` oublié | relancer le bloc entier |
| La marque ne s'affiche pas | délai de propagation, ou cache du navigateur | fenêtre InPrivate, attendre 10 à 15 min |

## Bonus

Les **paramètres d'accès inter-locataire** règlent la relation avec **un tenant Entra ID** précis (entrant et sortant) : quelles applications, quels utilisateurs, et surtout les **paramètres de confiance** (accepter la MFA, l'appareil conforme ou joint hybride déjà validés par le tenant d'origine). Les paramètres de collaboration externe règlent **qui peut inviter qui**, quel que soit le fournisseur d'identité de l'invité. Pour la marque par langue : **Marque de l'entreprise > Ajouter une langue**.
