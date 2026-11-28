# Correction du TP 02 – Utilisateurs, groupes, licences et SSPR

Fichiers corrigés, aux mêmes chemins qu'à la racine :
- `solutions/02-utilisateurs-groupes/scripts/creer-recrues.ps1` (le script du prestataire, corrigé) ;
- `solutions/02-utilisateurs-groupes/scripts/creer-groupes.ps1` (avec le bonus `-AttribuerLicence`).

Rappel : sur cette branche, `scripts/creer-recrues.ps1` est l'état **de départ** (bogué). Pour comparer : `git diff --no-index scripts\creer-recrues.ps1 solutions\02-utilisateurs-groupes\scripts\creer-recrues.ps1`. Pour repartir de la correction : `Copy-Item solutions\02-utilisateurs-groupes\scripts\*.ps1 scripts\ -Force`.

## Déroulé attendu

| Heure | Étape | Point de contrôle |
|-------|-------|-------------------|
| 14h10 | 1. Bugs | erreurs du script vues ; `invalid usage location` vu puis corrigé sur `test.licence` |
| 14h20 | 2. Script corrigé | 12 recrues créées, second passage sans erreur |
| 14h42 | 3. Groupes attribués | `SG-Comptables` (8 membres), `Equipe-Lorient` (3 membres) |
| 14h55 | 4. Groupes dynamiques | `DYN-Paie` et `DYN-Tous-Comptables` créés, calcul en cours |
| 15h15 | pause | les groupes dynamiques se calculent |
| 15h30 | 5. `creer-groupes.ps1` | `SG-SSPR-Pilote` et `LIC-Entra-P2` créés, script idempotent |
| 15h42 | 6. Licence par groupe | `AssignedByGroup` = Id de `LIC-Entra-P2` |
| 15h57 | 7. Identité managée | `id-brumea-sauvegarde` visible en `ManagedIdentity` |
| 16h17 | 8. SSPR | Léa inscrite (2 méthodes) et réinitialisée ; Manon refusée |
| 16h45 | fin | QCM du jour 1 |

## Réponses

**Q1.** Les défauts du script du prestataire :
1. UPN en `@brumea.local` : domaine non vérifié (non routable), `New-MgUser` refuse.
2. Pas de `UsageLocation` : une licence attribuée directement exige un pays d'utilisation (les services disponibles et les règles d'export varient selon le pays) ; `Set-MgUserLicense` échoue.
3. Licence attribuée à la main, compte par compte, et sur `Select-Object -First 1` : la « première » licence du tenant, au hasard de l'ordre renvoyé par Graph (P2 aujourd'hui, peut-être une licence Teams demain).
4. Aucune gestion d'erreur : `New-MgUser` échoue mais la boucle continue, et `Set-MgUserLicense` reçoit un `UserId` vide. Le script « plante au milieu » sans dire ce qui est fait.
5. Pas idempotent : relancé, il tente de recréer les comptes existants (`Another object with the same value for property userPrincipalName already exists`).
6. Accents et espaces gardés dans l'alias : `m.quéré@…`, `h.le gall@…` (l'espace est retiré par `-replace ' '`, mais pas les accents). Les caractères accentués sont refusés dans `mailNickname` et posent problème dans les UPN.
7. Mot de passe identique pour toutes les recrues, écrit dans le script (donc dans Git), et `ForceChangePasswordNextSignIn = $false` : il ne sera jamais changé.
8. Aucun contrôle du tenant : lancé avec une session Graph restée ouverte sur un autre tenant, il y crée les comptes.
9. Le paramètre `-Tenant` est obligatoire mais inutilisé.

**Q2.** Un **groupe de sécurité** sert à donner des droits : accès aux applications, licences, accès conditionnel, rôles (s'il est « attribuable à un rôle »), ressources Azure. Un **groupe Microsoft 365** (`Unified`) crée aussi un espace de collaboration : boîte et calendrier partagés, site SharePoint, bloc-notes, Planner, et Teams s'il est « teamifié ». Il peut lui aussi servir de cible pour l'accès aux applications, mais il a toujours une adresse de messagerie et ses propriétaires gèrent souvent les membres eux-mêmes. Pour l'accès à une application : un groupe de sécurité. Pour une équipe Teams : un groupe Microsoft 365.

**Q3.** `-contains` cherche une sous-chaîne. Les règles des groupes dynamiques ne sont pas sensibles à la casse ; écrire `"omptable"` montre qu'on attrape « Comptable », « Assistante comptable » et « Expert-comptable » sans se poser la question, mais `"comptable"` aurait marché aussi. Le groupe ne contiendra pas que des comptables : au TP 04, **Anne Guillou**, `Experte-comptable associée` (service Direction), y entrera, alors qu'elle est associée. À l'inverse, Julien Martin, `Chef de mission`, n'y sera pas. Une règle sur un texte libre (la fonction) est fragile : mieux vaut une règle sur un attribut normalisé (`department`, `employeeType`, un attribut d'extension).

**Q4.** `SG-Comptables` ne change que si quelqu'un ajoute ou retire des membres : une recrue arrivée en janvier n'y sera pas, un comptable devenu gestionnaire de paie y restera. `DYN-Tous-Comptables` suit les attributs : il se met à jour tout seul à chaque arrivée, départ ou changement de fonction (et se trompe si la fonction est mal saisie). Le groupe attribué demande un processus (et une révision d'accès, TP 11) ; le groupe dynamique demande des attributs fiables (le fichier RH, puis l'AD).

**Q5.** `displayName` n'est **pas unique** dans Entra ID : on peut créer deux groupes `SG-Comptables`. Le script prend le premier trouvé (`-Top 1`) et pourrait ajouter les membres au mauvais. L'identifiant fiable est l'`Id` (objectId). Dans un vrai script, on vérifie qu'il n'y a qu'un groupe de ce nom (et on s'arrête sinon), ou on mémorise les Id dans un fichier de configuration. Seul `mailNickname` est unique pour les groupes à messagerie.

**Q6.** La licence suit l'appartenance au groupe : une recrue créée reçoit sa licence dès que le groupe la contient, sans action humaine, sans oubli, et on voit dans le portail les erreurs (pays manquant, licences épuisées). La licence est retirée automatiquement quand le compte sort du groupe. Avec la règle `user.accountEnabled -eq true`, un compte **désactivé** sort du groupe : sa licence est libérée et peut servir à quelqu'un d'autre. Attention : si un compte a **aussi** une licence directe, elle reste (les deux attributions coexistent) ; c'est un cas fréquent après une migration.

**Q7.**

| | `svc-sauvegarde` (compte de service AD) | `id-brumea-sauvegarde` (identité managée) |
|--|----------------------------------------|-------------------------------------------|
| Secret | un mot de passe, connu de 3 personnes | un certificat géré par Azure, jamais visible |
| Qui le change | personne (`PasswordNeverExpires`) | Azure, automatiquement (rotation transparente) |
| Départ d'un administrateur | il faudrait changer le mot de passe partout où il est saisi | rien à faire |
| Utilisable pour | se connecter de façon interactive, n'importe où | obtenir des jetons depuis la ressource Azure à laquelle elle est attachée |

L'équivalent dans l'AD est le **compte de service administré de groupe** (gMSA) : son mot de passe de 240 caractères est généré et changé par l'AD, et seuls les serveurs autorisés peuvent le lire. On en verra un au TP 04 : l'agent Cloud Sync en crée un.

**Q8.** Nous avons créé une identité managée **attribuée par l'utilisateur** : une ressource Azure à part entière (dans `rg-brumea-identites`), qu'on peut attacher à plusieurs ressources (machines virtuelles, Functions, Automation) et qui survit à leur suppression. Une identité **attribuée par le système** est liée à une seule ressource et supprimée avec elle : idéale pour une ressource unique dont l'identité ne doit servir qu'à elle. On choisit l'identité attribuée par l'utilisateur quand plusieurs ressources doivent avoir les mêmes droits, ou quand on veut préparer les droits (RBAC) avant de créer la ressource.

**Q9.** Oui, toujours, quel que soit le réglage : SSPR est activé d'office pour les rôles d'administration, avec une stratégie plus stricte que l'on ne peut pas assouplir. Elle exige **deux** méthodes (parmi application mobile, e-mail, téléphone mobile, téléphone de bureau) et n'accepte jamais les questions de sécurité. On peut la désactiver par Graph (`allowedToUseSSPR` de la stratégie d'autorisation), mais ce n'est pas recommandé.

**Q10.** Oui pour l'inscription et la vérification, mais le nouveau mot de passe doit être écrit dans l'AD, qui fait foi pour un compte synchronisé. Il faut activer l'**écriture différée du mot de passe** (password writeback) : option de Microsoft Entra Connect Sync ou de Cloud Sync (TP 04), puis **Protection > Réinitialisation du mot de passe > Intégration locale > Activer l'écriture différée du mot de passe**. Elle demande une licence P1 et des droits AD pour le compte de synchronisation (réinitialiser le mot de passe sur les OU concernées).

**Q11.** Les transmettre par un canal séparé (au manager, sous enveloppe le jour de l'arrivée), puis supprimer le fichier ; ne jamais le copier dans le dépôt ni l'envoyer par courriel. Mieux : ne pas envoyer de mot de passe du tout, mais un **passe d'accès temporaire** (TAP, TP 06), valable quelques heures, avec lequel la recrue inscrit directement une méthode sans mot de passe (passkey dans Authenticator) le jour de son arrivée.

**Q12.** Les **désactiver** dès la fin du contrat (`Update-MgUser -AccountEnabled:$false`) : la connexion est bloquée, la licence libérée (règle de `LIC-Entra-P2`), les données et l'historique conservés. Les supprimer plus tard, après la période de conservation décidée par Brumea. Une suppression est réversible pendant 30 jours seulement (TP 12), et elle libère immédiatement l'UPN, qu'une autre recrue pourrait reprendre.

## Le script corrigé : creer-recrues.ps1

Les changements essentiels :

```powershell
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)] [string] $Tenant,
    [Parameter(Mandatory)] [string] $Domaine,
    [string] $PaysUtilisation = "FR",
    …
)
function ConvertTo-Alias([string] $Prenom, [string] $Nom) {
    $texte = ("{0}.{1}" -f $Prenom.Substring(0, 1), $Nom).ToLowerInvariant().Normalize([Text.NormalizationForm]::FormD)
    $sansAccents = -join ($texte.ToCharArray() | Where-Object {
            [Globalization.CharUnicodeInfo]::GetUnicodeCategory($_) -ne [Globalization.UnicodeCategory]::NonSpacingMark })
    $sansAccents -replace "[^a-z0-9.\-]", ""
}
…
$existant = Get-MgUser -Filter "userPrincipalName eq '$upn'" -ErrorAction SilentlyContinue
if ($existant) { … "existe déjà" … ; continue }
New-MgUser … -UserPrincipalName "$alias@$Domaine" -UsageLocation $PaysUtilisation -CompanyName "Brumea" `
    -PasswordProfile @{ Password = $motDePasse; ForceChangePasswordNextSignIn = $true }
```

Et plus de `Get-MgSubscribedSku` ni de `Set-MgUserLicense`. Les 12 alias obtenus : `l.corre`, `h.legall`, `c.perrot`, `y.bellec`, `m.quere`, `t.hamon`, `i.leroux`, `l.prigent`, `c.nedelec`, `m.kerherve`, `z.lecorre`, `n.gueguen`.

## Le script corrigé : creer-groupes.ps1

```powershell
@{ Nom = "LIC-Entra-P2"; Type = "Dynamique"; Description = "Licence Microsoft Entra ID P2 par groupe"; Regle = '(user.accountEnabled -eq true) -and (user.userType -eq "Member")' }
…
"M365" {
    $groupe = New-MgGroup -DisplayName $def.Nom -Description $def.Description -MailNickname $alias `
        -GroupTypes "Unified" -MailEnabled -SecurityEnabled:$false -Visibility "Private"
}
"Dynamique" {
    $groupe = New-MgGroup -DisplayName $def.Nom -Description $def.Description -MailNickname $alias `
        -SecurityEnabled -MailEnabled:$false -GroupTypes "DynamicMembership" `
        -MembershipRule $def.Regle -MembershipRuleProcessingState "On"
}
…
New-MgGroupMember -GroupId $r.Groupe.Id -DirectoryObjectId $u.Id
$ajoutes++
```

Le bonus `-AttribuerLicence` :

```powershell
$sku = Get-MgSubscribedSku -All | Where-Object SkuPartNumber -eq "AAD_PREMIUM_P2"
$lic = Get-MgGroup -Filter "displayName eq 'LIC-Entra-P2'" -Property Id, AssignedLicenses -Top 1
if ($lic.AssignedLicenses.SkuId -notcontains $sku.SkuId) {
    Set-MgGroupLicense -GroupId $lic.Id -AddLicenses @(@{ SkuId = $sku.SkuId }) -RemoveLicenses @()
}
```

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| `New-MgUser` : `The domain portion of the userPrincipalName property is invalid` | `$Domaine` non vérifié ou mal saisi (`<domaine-du-lab>` resté tel quel) | `Get-MgDomain` ; terminer le TP 01 ou `$Domaine = $Tenant` |
| `New-MgUser` : `The specified password does not comply with password complexity requirements` | mot de passe trop simple | longueur ≥ 8, trois types de caractères parmi quatre |
| `New-MgUser` : `Invalid value specified for property 'mailNickname'` | accent ou espace dans l'alias | fonction `ConvertTo-Alias` |
| `Unsupported or invalid query filter clause` sur `companyName` | requête avancée sans `-ConsistencyLevel eventual` | ajouter `-ConsistencyLevel eventual -CountVariable nb` |
| `-WhatIf` ne simule rien, ou erreur `A parameter cannot be found that matches parameter name 'WhatIf'` | `[CmdletBinding(SupportsShouldProcess)]` absent ou placé après `param` | le mettre juste avant `param(` |
| `DYN-…` reste vide | calcul en cours (jusqu'à une heure), ou faute dans la règle | **Groupes > le groupe > Membres dynamiques > Valider les règles** ; attendre |
| `New-MgGroup` dynamique : `Dynamic membership rule is invalid` | guillemets : la règle doit être entre apostrophes en PowerShell (`'user.department -eq "Paie"'`) | corriger les guillemets |
| `New-MgGroup` M365 : `Insufficient privileges` | scope `Group.ReadWrite.All` manquant | reconnexion avec le bloc du point de départ |
| Licence par groupe : état **Erreur** sur un compte | licences épuisées (100 sur un essai) ou conflit de services | **Groupes > LIC-Entra-P2 > Licences** : la colonne d'erreur dit pourquoi ; **Retraiter** |
| `az group create` : `No subscription found` ou `AuthorizationFailed` | session `az` sans abonnement, ou pas de droit Contributeur | `az account set --subscription <id>` ; prévenir le formateur |
| `Get-MgServicePrincipal` ne trouve pas l'identité managée | quelques secondes de réplication | relancer ; vérifier le nom exact |
| Léa n'a pas l'assistant d'inscription | SSPR pas encore actif pour le groupe, ou Léa pas dans `SG-SSPR-Pilote` | `Get-MgGroupMember` ; attendre 2 à 3 min après l'enregistrement |
| <https://aka.ms/sspr> : « Vous ne pouvez pas réinitialiser votre mot de passe car vous n'êtes pas inscrit » | Léa n'a enregistré qu'une méthode | se reconnecter et compléter sur <https://aka.ms/mysecurityinfo> |
| Le SMS n'arrive pas | opérateur, numéro mal saisi (+33) | utiliser la méthode E-mail |

## Bonus

`EmployeeHireDate` fait partie des attributs du « cycle de vie » (dates d'embauche et de départ) : on peut les modifier seulement avec `User-LifeCycleInfo.ReadWrite.All`, car ils déclenchent les workflows de cycle de vie d'Entra ID Governance (par exemple : envoyer un TAP au manager la veille de l'arrivée). Microsoft les a séparés pour qu'une application qui gère les comptes ne puisse pas, sans le vouloir, déclencher ou fausser ces workflows. La règle `(user.department -eq "Paie") -and (user.accountEnabled -eq true)` exclut les comptes désactivés. `az role assignment list` est vide : une identité managée n'a aucun droit tant qu'on ne lui en donne pas.
