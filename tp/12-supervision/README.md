# TP 12 – Supervision et récupération

| Durée | Branche | Correction |
|-------|---------|------------|
| 55 min (14h20 – 15h15) | `tp-12-supervision` | `solutions/12-supervision/` (`README.md` et `scripts/`) |

## L'incident

> Vendredi, 8h50. Tom Hamon, gestionnaire de paie à Lorient : « Le groupe Equipe-Lorient a disparu, avec la boîte partagée et le calendrier de la paie. Qui l'a supprimé ? » À 9h05, Anne Guillou, experte-comptable associée à Rennes, appelle Gwenaëlle : elle ne peut plus se connecter à rien. Son compte a été effacé de l'Active Directory pendant le « ménage des comptes inutilisés » de la veille. Et Yanis Bellec, recrue de Lorient, n'apparaît plus dans l'annuaire. Inès veut savoir qui, quand, comment, et Gwenaëlle veut tout le monde au travail avant midi.

## Objectifs

- Lire et filtrer les journaux de connexion : interactifs, non interactifs, échecs, codes d'erreur.
- Retrouver dans les journaux d'audit qui a fait quoi, et quand.
- Restaurer un groupe Microsoft 365 et un utilisateur cloud supprimés (corbeille de 30 jours).
- Comprendre pourquoi un utilisateur synchronisé se restaure depuis l'AD (corbeille AD).
- Situer les rapports, classeurs, Microsoft Sentinel et Entra ID Governance.

## Point de départ

Sur SRV01, connecté en `BRUMEA\Administrateur`, dans PowerShell 7 (`pwsh`) :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-12-supervision
$NN      = "01"
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "AuditLog.Read.All", "Directory.ReadWrite.All", `
    "User.ReadWrite.All", "Group.ReadWrite.All"
Import-Module ActiveDirectory
Get-ADDomain -Server DC01 | Select-Object DNSRoot
```

**Résultat attendu** : `brumea.local`. Le module ActiveDirectory est installé sur SRV01 (`lab/preparer-srv01.ps1`) : on pilote DC01 sans changer de machine.

`tp/12-supervision/journal-audit-24h.ps1` est le squelette de l'étape 6.

## Étapes

### Étape 1 – Activer la corbeille AD, puis provoquer l'incident (7 min)

La corbeille AD doit être activée **avant** une suppression : elle ne récupère pas ce qui a été effacé avant elle.

```powershell
(Get-ADOptionalFeature -Server DC01 -Filter "Name -like 'Recycle Bin*'").EnabledScopes.Count
Enable-ADOptionalFeature -Server DC01 -Identity "Recycle Bin Feature" -Scope ForestOrConfigurationSet -Target "brumea.local" -Confirm:$false
(Get-ADOptionalFeature -Server DC01 -Filter "Name -like 'Recycle Bin*'").EnabledScopes.Count
```

**Résultat attendu** : `0`, puis rien, puis `1` (ou plus). Si la deuxième commande répond que la fonctionnalité est déjà activée, c'est que la corbeille l'était : continuez.

Notez les identifiants avant suppression, puis supprimez :

```powershell
$Anne   = Get-MgUser -Filter "displayName eq 'Anne Guillou'" -Property Id, DisplayName, UserPrincipalName, OnPremisesSyncEnabled
$Yanis  = Get-MgUser -Filter "displayName eq 'Yanis Bellec'"
$Equipe = Get-MgGroup -Filter "displayName eq 'Equipe-Lorient'"
$Anne, $Yanis | Select-Object DisplayName, Id, OnPremisesSyncEnabled
$Equipe | Select-Object DisplayName, Id

Remove-MgGroup -GroupId $Equipe.Id
Remove-MgUser -UserId $Yanis.Id
Remove-ADUser -Server DC01 -Identity a.guillou -Confirm:$false
powershell.exe -NoProfile -Command "Import-Module ADSync; Start-ADSyncSyncCycle -PolicyType Delta"
```

**Résultat attendu** : Anne `OnPremisesSyncEnabled` = `True`, Yanis vide (compte cloud) ; puis les trois suppressions sans message, et `Result : Success` pour la synchronisation.

> `Start-ADSyncSyncCycle` est un module de Windows PowerShell 5.1, d'où l'appel par `powershell.exe`. Si la réponse est `Busy`, une synchronisation tourne déjà : relancez la commande une minute plus tard.

**Q1** – Pourquoi la corbeille AD ne peut-elle pas récupérer un objet supprimé avant son activation ? Peut-on la désactiver ensuite ?

### Étape 2 – Les journaux de connexion (10 min)

**Identité** > **Surveillance et intégrité** > **Journaux de connexion**.

1. Onglet **Connexions utilisateur (interactives)**. Filtre **Date** : **Dernières 24 heures**. **+ Ajouter des filtres** > **Statut** > **Appliquer** > **Échec**.
2. Ouvrez trois échecs différents. Pour chacun, relevez dans **Informations de base** le **Code d'erreur de connexion** et la **Raison de l'échec**, et dans l'onglet **Accès conditionnel** la stratégie en cause.
3. Retirez le filtre **Statut**, ajoutez le filtre **Utilisateur** : `secours01`. Vous retrouvez la connexion de test du TP 07.
4. Onglet **Connexions utilisateur (non interactives)** : sans filtre, les lignes sont bien plus nombreuses. Ouvrez-en une : l'application, la ressource, le type de jeton.
5. Onglets **Connexions du principal de service** et **Connexions de l'identité managée** : notez ce que vous y voyez (peut-être rien).

En PowerShell :

```powershell
Get-MgAuditLogSignIn -Filter "status/errorCode ne 0" -Top 15 |
    Select-Object CreatedDateTime, UserPrincipalName, AppDisplayName,
        @{ n = "Code"; e = { $_.Status.ErrorCode } }, @{ n = "Raison"; e = { $_.Status.FailureReason } }, ConditionalAccessStatus |
    Format-Table -AutoSize
```

**Résultat attendu** : les 15 derniers échecs, du plus récent au plus ancien, avec des codes comme `50126`, `50074`, `53003`, `50105`.

**Q2** – Remplissez : code, signification, TP qui l'a provoqué, pour chacun des codes que vous avez trouvés. Qu'est-ce qu'une connexion **non interactive** ?

### Étape 3 – Les journaux d'audit : qui a supprimé ? (10 min)

**Surveillance et intégrité** > **Journaux d'audit**. Filtre **Date** : **24 heures** ; **Catégorie** : **GroupManagement** ; **Activité** : **Delete group** > **Appliquer**.

Ouvrez la ligne `Equipe-Lorient` : onglets **Activité** (date, statut, **Initié par (acteur)** : utilisateur, application, adresse IP) et **Cibles**.

Recommencez avec **Catégorie** : **UserManagement**, **Activité** : **Delete user**. Deux lignes : Yanis Bellec, et Anne Guillou. Comparez l'acteur des deux.

```powershell
Get-MgAuditLogDirectoryAudit -Filter "activityDisplayName eq 'Delete user' or activityDisplayName eq 'Delete group'" -Top 10 |
    Select-Object ActivityDateTime, ActivityDisplayName,
        @{ n = "Par"; e = { if ($_.InitiatedBy.User.UserPrincipalName) { $_.InitiatedBy.User.UserPrincipalName } else { $_.InitiatedBy.App.DisplayName } } },
        @{ n = "Cible"; e = { $_.TargetResources[0].DisplayName } } |
    Format-Table -AutoSize
```

**Résultat attendu** : trois lignes. `Equipe-Lorient` et `Yanis Bellec` supprimés par `admin@…` ; `Anne Guillou` supprimée par le compte de synchronisation (`Sync_SRV01_…`) ou l'application d'Entra Connect.

> **Délai** : un événement met en général 2 à 5 minutes (parfois davantage) à apparaître dans le journal d'audit. S'il manque une ligne, passez à l'étape 4 et revenez à cette commande à la fin.

**Q3** – Qui a supprimé Anne Guillou, d'après le journal ? Qui l'a réellement supprimée, et où chercheriez-vous la preuve ?

### Étape 4 – Restaurer (12 min)

**Le groupe** : **Identité** > **Groupes** > **Groupes supprimés** > cochez `Equipe-Lorient` > **Restaurer le groupe** > **Oui**.

**La recrue**, en PowerShell :

```powershell
Get-MgDirectoryDeletedItemAsUser -All | Select-Object DisplayName, Id, DeletedDateTime
Restore-MgDirectoryDeletedItem -DirectoryObjectId $Yanis.Id | Select-Object Id
Get-MgUser -UserId $Yanis.Id | Select-Object DisplayName, AccountEnabled
```

**Résultat attendu** : deux utilisateurs supprimés (Yanis Bellec et Anne Guillou), puis l'`Id` de Yanis, puis `Yanis Bellec  True`.

**Anne, synchronisée** : regardez-la d'abord dans **Utilisateurs** > **Utilisateurs supprimés** : colonne **Synchronisation locale activée** = **Oui**. Ne la restaurez **pas** depuis le portail : sa source est l'AD. Restaurez-la dans l'AD, puis synchronisez :

```powershell
Get-ADObject -Server DC01 -Filter "sAMAccountName -eq 'a.guillou'" -IncludeDeletedObjects | Restore-ADObject
Get-ADUser -Server DC01 -Identity a.guillou -Properties MemberOf | Select-Object Name, Enabled, DistinguishedName, MemberOf
powershell.exe -NoProfile -Command "Import-Module ADSync; Start-ADSyncSyncCycle -PolicyType Delta"
```

**Résultat attendu** : `Anne Guillou  True  CN=Anne Guillou,OU=Rennes,OU=Cabinets,OU=Brumea,DC=brumea,DC=local` et `MemberOf` contient `GG-Direction` ; puis `Result : Success`.

Attendez une minute, puis :

```powershell
Get-MgUser -UserId $Anne.Id -Property DisplayName, Id, OnPremisesSyncEnabled, AccountEnabled |
    Select-Object DisplayName, Id, OnPremisesSyncEnabled, AccountEnabled
$Anne.Id
```

**Résultat attendu** : Anne, avec **le même `Id`** qu'avant la suppression, `OnPremisesSyncEnabled` = `True`. Si `Get-MgUser` répond `Request_ResourceNotFound`, la synchronisation n'est pas encore passée : relancez-la et attendez encore une minute.

**Q4** – Pourquoi ne pas avoir restauré Anne depuis le portail ? Qu'a-t-elle retrouvé en revenant avec le même `Id` ? Et pourquoi la même manipulation serait-elle impossible pour le groupe de sécurité `SG-Comptables` ?

### Étape 5 – Rapports, classeurs, et au-delà (6 min)

1. **Surveillance et intégrité** > **Utilisation et insights** : ouvrez **Activité des méthodes d'authentification** (inscriptions et usages des méthodes du TP 06).
2. **Surveillance et intégrité** > **Journaux d'approvisionnement** : les créations et mises à jour de Cloud Sync pour l'OU `Quimper` (TP 04).
3. **Surveillance et intégrité** > **Classeurs** : la galerie. **Démonstration du formateur** : le classeur **Insights et rapports de l'accès conditionnel** sur un tenant dont les journaux partent vers Log Analytics (`law-brumea`, bonus du TP 08) ; Microsoft Sentinel (évocation) ; Entra ID Governance (évocation).

**Q5** – Le journal de connexion garde 30 jours de données. Comment Inès répondra-t-elle, en septembre, à la question « qui s'est connecté au compte d'Anne en mars » ? Que rajoute Microsoft Sentinel ?

### Étape 6 – Le script `journal-audit-24h.ps1` (10 min)

```powershell
Copy-Item tp\12-supervision\journal-audit-24h.ps1 scripts\
notepad scripts\journal-audit-24h.ps1
```

Complétez les deux `TODO` :

| TODO | À écrire |
|------|----------|
| 1 | L'acteur (`$par`) : l'UPN de `InitiatedBy.User` s'il existe, sinon le nom de `InitiatedBy.App`, sinon `?` |
| 2 | Les événements sensibles : ceux dont l'activité correspond à l'expression régulière `$motif` fournie (suppressions, restaurations, rôles, stratégies, mots de passe) |

```powershell
.\scripts\journal-audit-24h.ps1
.\scripts\journal-audit-24h.ps1 -Heures 4 -Csv $HOME\audit.csv
```

**Résultat attendu** : le nombre d'événements des dernières 24 heures, les 15 activités les plus fréquentes, puis en jaune la liste des événements sensibles : `Delete group`, `Delete user` (deux fois), `Restore group`, `Restore user`, les activations PIM du TP 11 si elles datent de moins de 24 heures, etc.

**Q6** – Quelles activités sensibles le script affiche-t-il, en plus de celles de ce TP ? Que faudrait-il pour qu'il tourne chaque matin et envoie le résultat à Inès ?

## Questions de fin

7. Répondez à Tom Hamon et à Gwenaëlle, en trois phrases chacun : qui, quand, et ce qui a été fait.
8. Les comptes de secours ne servent qu'en cas d'urgence. Comment être prévenu à chaque connexion de l'un d'eux ?
9. Que se passe-t-il pour un groupe Microsoft 365 ou un utilisateur cloud supprimé il y a 31 jours ? Et si un administrateur pressé clique sur **Supprimer définitivement** ?

## Fin du TP

Ne supprimez rien. Vérifiez que tout est revenu :

```powershell
Get-MgGroup -Filter "displayName eq 'Equipe-Lorient'" | Select-Object DisplayName
Get-MgUser -Filter "displayName eq 'Yanis Bellec' or displayName eq 'Anne Guillou'" | Select-Object DisplayName, AccountEnabled
Get-MgDirectoryDeletedItemAsUser -All | Measure-Object | Select-Object Count
```

**Résultat attendu** : `Equipe-Lorient`, les deux utilisateurs `True`, et `Count` = `0`.

## Bonus

- Si `law-brumea` reçoit les journaux (bonus du TP 08), créez une règle d'alerte : portail Azure > `law-brumea` > **Journaux**, requête `SigninLogs | where UserPrincipalName startswith "secours"`, puis **+ Nouvelle règle d'alerte**, fréquence 5 minutes, seuil `> 0`, action : courriel à votre adresse.
- Créez un groupe de sécurité jetable (`New-MgGroup -DisplayName "SG-Test-Suppression" -MailEnabled:$false -MailNickname "SG-Test-Suppression" -SecurityEnabled`), supprimez-le, puis cherchez-le dans **Groupes supprimés**. Ne faites jamais l'essai sur un groupe utilisé (`SG-Comptables`, `SG-Dossiers-Lecteurs`) : combien d'affectations faudrait-il refaire à la main ?
- `Get-MgAuditLogDirectoryAudit -Filter "category eq 'RoleManagement'" -Top 20` : retrouvez les activations PIM de Yannick.
