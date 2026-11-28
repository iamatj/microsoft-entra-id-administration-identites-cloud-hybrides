# TP 01 – Configurer le tenant

| Durée | Branche | Correction |
|-------|---------|------------|
| 85 min (jour 1 : 70 min de 11h20 à 12h30, déjeuner, puis 15 min de 13h30 à 13h45) | `tp-01-configuration-tenant` | `solutions/01-configuration-tenant/` (`README.md` et `scripts/parametres-tenant.ps1`) |

## L'incident

> Lundi, 11h. Inès fait défiler la liste des comptes : tout le monde est en `@brumea01.onmicrosoft.com`. « Les clients vont recevoir des courriels d'une adresse qui ressemble à de l'hameçonnage. » Yannick découvre dans le journal d'audit qu'un « consultant » externe a été invité, et qu'une application nommée « Test-Stagiaire » aurait pu être inscrite par n'importe qui. Personne n'a validé ni l'un ni l'autre.

## Objectifs

- Ajouter un domaine personnalisé, le vérifier par un enregistrement DNS TXT, et en faire le domaine principal.
- Activer la sécurité par défaut et comprendre pourquoi on la remplacera par l'accès conditionnel au TP 07.
- Fermer les paramètres trop ouverts : inscription d'applications, création de tenants, accès au centre d'administration.
- Encadrer la collaboration externe : qui peut inviter, quels domaines.
- Personnaliser la page de connexion (marque de la société).
- Écrire `scripts/parametres-tenant.ps1`, qui contrôle et corrige ces réglages par Graph.

## Point de départ

Sur **SRV01**, dans **PowerShell 7** :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-01-configuration-tenant
```

```powershell
$NN      = "01"                           # votre numéro de participant
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"   # remplacez <domaine-du-lab> par le domaine donné par le formateur
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "Domain.ReadWrite.All", "Policy.Read.All", "Policy.ReadWrite.Authorization", "User.Read.All", "AuditLog.Read.All"
```

**Résultat attendu** : le prompt revient sans erreur. Si une fenêtre de consentement apparaît, c'est normal : vous demandez de nouveaux scopes par rapport au TP 00.

> **Pas de domaine personnalisé dans votre lab ?** Le formateur vous le dit en début de TP. Dans ce cas, faites `$Domaine = $Tenant`, lisez l'étape 1 sans l'exécuter, et passez directement à l'étape 2. Les TP suivants fonctionnent en `onmicrosoft.com`.

## Étape 1 – Ajouter le domaine personnalisé (12 min)

```powershell
New-MgDomain -Id $Domaine | Select-Object Id, IsVerified, AuthenticationType
```

**Résultat attendu** : `Id` = `brumeaNN.<domaine-du-lab>`, `IsVerified` = `False`, `AuthenticationType` = `Managed`.

```powershell
Get-MgDomainVerificationDnsRecord -DomainId $Domaine |
    Where-Object RecordType -eq "Txt" |
    ForEach-Object { "{0}  TXT  {1}" -f $Domaine, $_.AdditionalProperties.text }
```

**Résultat attendu** : une ligne du type `brumea01.<domaine-du-lab>  TXT  MS=ms12345678`.

**Transmettez cette ligne au formateur** (dans la discussion de la classe) : c'est lui qui gère la zone DNS du lab et qui ajoute l'enregistrement. Vous vérifierez le domaine après le déjeuner, le temps que le DNS se propage.

Regardez la même chose dans le portail : <https://entra.microsoft.com>, **Identité > Paramètres > Noms de domaine**. Votre domaine apparaît avec l'état **Non vérifié**. Cliquez dessus : le portail affiche le même enregistrement TXT (et propose un MX, inutile ici).

**Q1** – Pourquoi Microsoft exige-t-il un enregistrement DNS pour vérifier un domaine ? Pourquoi ne pourra-t-on jamais supprimer `brumeaNN.onmicrosoft.com` ?

**Q2** – Pourquoi n'est-il pas possible d'ajouter `brumea.local` comme domaine du tenant ? Quelle conséquence pour les comptes de l'AD (on y reviendra au TP 04) ?

## Étape 2 – La sécurité par défaut (8 min)

Lisez l'état actuel :

```powershell
Get-MgPolicyIdentitySecurityDefaultEnforcementPolicy | Select-Object DisplayName, IsEnabled
```

**Résultat attendu** : `IsEnabled` = `False` (c'est l'état laissé par le prestataire).

Activez-la dans le portail : **Identité > Vue d'ensemble**, onglet **Propriétés**, en bas : **Gérer les paramètres de sécurité par défaut**. Dans le volet, **Sécurité par défaut** : **Activé**, puis **Enregistrer**.

Relancez la commande `Get-MgPolicyIdentitySecurityDefaultEnforcementPolicy`. **Résultat attendu** : `IsEnabled` = `True`.

> **À quoi vous attendre.** À la prochaine connexion, `admin` devra s'inscrire à Microsoft Authenticator (« Plus d'informations requises ») et fera la MFA à chaque connexion d'administration. Les utilisateurs ont 14 jours pour s'inscrire. Installez Microsoft Authenticator sur votre téléphone si ce n'est pas fait : vous en aurez besoin toute la formation.

**Q3** – Que fait concrètement la sécurité par défaut ? Citez quatre protections. Pourquoi la désactivera-t-on au TP 07, alors qu'elle protège ?

## Étape 3 – Les paramètres utilisateur (12 min)

**Identité > Utilisateurs > Paramètres des utilisateurs**. Réglez :

| Paramètre | Valeur |
|-----------|--------|
| Les utilisateurs peuvent inscrire des applications | **Non** |
| Empêcher les utilisateurs non-administrateurs de créer des locataires | **Oui** |
| Les utilisateurs peuvent créer des groupes de sécurité | laisser **Oui** (on en reparle en question) |
| Restreindre l'accès au portail d'administration Microsoft Entra | **Oui** |
| Connexions de compte LinkedIn | **Non** |

Cliquez sur **Enregistrer**.

Vérifiez par Graph :

```powershell
(Get-MgPolicyAuthorizationPolicy).DefaultUserRolePermissions | Format-List AllowedToCreateApps, AllowedToCreateTenants, AllowedToCreateSecurityGroups, AllowedToReadOtherUsers
```

**Résultat attendu** : `AllowedToCreateApps` = `False`, `AllowedToCreateTenants` = `False`, `AllowedToCreateSecurityGroups` = `True`, `AllowedToReadOtherUsers` = `True`.

**Q4** – « Restreindre l'accès au portail d'administration » empêche-t-il un utilisateur de lire l'annuaire avec Graph PowerShell ou Azure CLI ? Qu'est-ce que ce réglage protège vraiment ?

**Q5** – Pourquoi est-il dangereux que n'importe quel salarié puisse inscrire une application dans le tenant ?

## Étape 4 – La collaboration externe (13 min)

D'abord, qui a invité le consultant ?

```powershell
Get-MgUser -Filter "userType eq 'Guest'" -Property DisplayName, Mail, UserPrincipalName, ExternalUserState, CreatedDateTime |
    Select-Object DisplayName, Mail, ExternalUserState, CreatedDateTime
Get-MgAuditLogDirectoryAudit -Filter "activityDisplayName eq 'Invite external user'" -Top 5 |
    Select-Object ActivityDateTime, @{ n = "Par"; e = { $_.InitiatedBy.User.UserPrincipalName } }, @{ n = "Invité"; e = { $_.TargetResources[0].UserPrincipalName } }, Result
```

**Résultat attendu** : `Consultant externe`, `consultant.brumea@example.com`, `ExternalUserState` = `PendingAcceptance` (il n'a jamais accepté l'invitation). Le journal d'audit montre l'invitation et le compte qui l'a faite (dans le lab, c'est `admin` : le script de préparation a joué le rôle du stagiaire).

Puis, dans le portail : **Identité > Identités externes > Paramètres de collaboration externe**. Réglez :

| Section | Valeur |
|---------|--------|
| Accès utilisateur invité | **L'accès des utilisateurs invités est limité aux propriétés et aux appartenances de leurs propres objets d'annuaire (le plus restrictif)** |
| Paramètres d'invitation des invités | **Seuls les utilisateurs affectés à des rôles d'administrateur spécifiques peuvent inviter des utilisateurs invités** |
| Activer l'inscription en libre-service des invités via les flux d'utilisateurs | **Non** |
| Restrictions de collaboration | **Autoriser les invitations uniquement aux domaines spécifiés (le plus restrictif)**, domaine cible : `partenaire.example` |

Cliquez sur **Enregistrer**.

> **Piège – ce qui existe déjà reste.** Ces réglages s'appliquent aux **nouvelles** invitations. L'invité `consultant.brumea@example.com` existe toujours, alors que `example.com` n'est plus autorisé. Pour s'en débarrasser, il faudrait le supprimer, ou le faire réviser (révision d'accès, TP 11). On le garde pour la suite de la formation.

**Q6** – Quels rôles peuvent encore inviter avec le réglage choisi ? Comment Inès peut-elle autoriser Gwenaëlle à inviter des experts partenaires sans la rendre administratrice ?

## Étape 5 – Le script parametres-tenant.ps1 (15 min)

Brumea veut pouvoir contrôler ces réglages à tout moment, et les remettre d'aplomb si quelqu'un les change. Ils sont tous dans un seul objet Graph : la **stratégie d'autorisation** (`authorizationPolicy`).

```powershell
Get-MgPolicyAuthorizationPolicy | Format-List AllowInvitesFrom, GuestUserRoleId, AllowEmailVerifiedUsersToJoinOrganization, BlockMsolPowerShell
Copy-Item tp\01-configuration-tenant\parametres-tenant.ps1 scripts\
notepad scripts\parametres-tenant.ps1
```

**Résultat attendu** de la première commande : `AllowInvitesFrom` = `adminsAndGuestInviters`, `GuestUserRoleId` = `2af84b1e-32c8-42b7-82bc-daa82404023b` (accès invité le plus restrictif), et deux autres valeurs à examiner.

Remplacez les `throw "TODO : …"` du script, puis lancez-le sans rien modifier :

```powershell
.\scripts\parametres-tenant.ps1
```

**Résultat attendu** : un tableau `Parametre | Actuel | Attendu | Conforme`. Les réglages faits dans le portail sont `OUI`. `BlockMsolPowerShell` et, selon le tenant, `AllowEmailVerifiedUsersToJoinOrganization` sont `NON`. La sécurité par défaut est affichée pour information.

Corrigez ce qui ne l'est pas :

```powershell
.\scripts\parametres-tenant.ps1 -Appliquer
```

**Résultat attendu** : `Modification appliquée.`, puis le même tableau, avec `OUI` partout.

**Q7** – À quoi sert `BlockMsolPowerShell` alors que le module MSOnline est retiré ? Et `AllowEmailVerifiedUsersToJoinOrganization` ?

## Étape 6 – La marque de la société (10 min)

Fabriquez un logo de bannière (245 × 36 pixels) :

```powershell
Add-Type -AssemblyName System.Drawing
$logo = Join-Path ([Environment]::GetFolderPath("MyDocuments")) "brumea-banniere.png"
$image = New-Object System.Drawing.Bitmap 245, 36
$dessin = [System.Drawing.Graphics]::FromImage($image)
$dessin.Clear([System.Drawing.Color]::White)
$dessin.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAlias
$police = New-Object System.Drawing.Font "Segoe UI", 22, ([System.Drawing.FontStyle]::Bold), ([System.Drawing.GraphicsUnit]::Pixel)
$dessin.DrawString("BRUMEA", $police, [System.Drawing.Brushes]::DarkSlateBlue, 2, 3)
$image.Save($logo, [System.Drawing.Imaging.ImageFormat]::Png)
$dessin.Dispose(); $image.Dispose()
Get-Item $logo | Select-Object FullName, Length
```

**Résultat attendu** : un fichier `brumea-banniere.png` de quelques kilo-octets dans vos Documents.

Dans le portail : **Identité > Expérience utilisateur > Marque de l'entreprise**, onglet **Marque par défaut**, bouton **Modifier** (ou **Personnaliser** si rien n'existe encore).

| Onglet | Paramètre | Valeur |
|--------|-----------|--------|
| De base | Couleur d'arrière-plan de la page | `#2F3E66` |
| Formulaire de connexion | Logo de bannière | `brumea-banniere.png` |
| Formulaire de connexion | Indicateur de nom d'utilisateur | `p.nom@brumeaNN.<domaine-du-lab>` |
| Formulaire de connexion | Texte de la page de connexion | `Brumea – accès réservé aux salariés et partenaires autorisés. Support : poste 4242.` |

**Vérifier + enregistrer**, puis **Enregistrer**. La marque met quelques minutes à s'afficher : vous la testerez après le déjeuner.

## Pause déjeuner (12h30 – 13h30)

Pendant la pause, le formateur ajoute vos enregistrements TXT dans la zone DNS du lab.

## Étape 7 – Vérifier le domaine et tester la marque (15 min)

Au retour, dans la même fenêtre PowerShell 7 (sinon, recollez le bloc de variables et le `Connect-MgGraph` du point de départ) :

```powershell
Resolve-DnsName -Name $Domaine -Type TXT | Select-Object Name, Strings
Confirm-MgDomain -DomainId $Domaine | Out-Null
Get-MgDomain -DomainId $Domaine | Select-Object Id, IsVerified, IsDefault
```

**Résultat attendu** : `Resolve-DnsName` affiche `MS=ms…` ; puis `IsVerified` = `True`, `IsDefault` = `False`.

> Si `Confirm-MgDomain` répond `Domain verification failed` : le TXT n'est pas encore visible depuis Internet. Vérifiez la valeur avec le formateur, attendez quelques minutes, relancez. En attendant, faites la marque ci-dessous.

Faites-en le domaine principal (le suffixe proposé par défaut à la création des comptes) :

```powershell
Update-MgDomain -DomainId $Domaine -IsDefault
Get-MgDomain | Select-Object Id, IsVerified, IsDefault
```

**Résultat attendu** : `IsDefault` = `True` sur `brumeaNN.<domaine-du-lab>`, `False` sur `brumeaNN.onmicrosoft.com`.

Testez la marque : ouvrez une fenêtre **InPrivate** d'Edge (Ctrl+Maj+N), allez sur <https://myapps.microsoft.com>, tapez `stagiaire.it@brumeaNN.onmicrosoft.com` puis **Suivant**. **Résultat attendu** : la page de mot de passe affiche le fond bleu Brumea, le logo et le texte de support. Fermez la fenêtre InPrivate sans vous connecter.

**Q8** – Pourquoi la marque n'apparaît-elle qu'après avoir saisi le nom d'utilisateur ? Comment l'afficher dès la première page ?

## Questions de fin

**Q9** – Le domaine principal est maintenant `brumeaNN.<domaine-du-lab>`. Les comptes existants (`admin`, `stagiaire.it`, `julien.martin`) ont-ils changé d'UPN ? Comment les faire passer sur le nouveau domaine, et lequel ne faut-il surtout pas changer ?

**Q10** – Citez trois outils pour administrer le tenant en dehors du Centre d'administration Microsoft Entra, et dans quel cas utiliser chacun.

## Fin du TP

Ne supprimez rien : le domaine, la sécurité par défaut, les paramètres et l'invité servent aux TP suivants. La sécurité par défaut reste **activée** jusqu'au TP 07.

## Bonus

- **Identité > Identités externes > Paramètres d'accès inter-locataire** : quelle est la différence avec les paramètres de collaboration externe ? Qu'est-ce que « Faire confiance à l'authentification multifacteur des locataires Microsoft Entra » ?
- Ajoutez au script un contrôle de la sécurité par défaut avec un paramètre `-AttenduSecuriteParDefaut` (`$true` aujourd'hui, `$false` à partir du TP 07).
- Ajoutez une **marque spécifique à la langue** (anglais) avec un texte différent, et testez avec Edge en anglais.
