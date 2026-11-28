# TP 13 – Atelier de synthèse : le cabinet de Saint-Malo

| Durée | Branche | Correction |
|-------|---------|------------|
| 55 min (15h35 – 16h30) | `tp-13-atelier-synthese` | `solutions/13-atelier-synthese/` (`README.md` et `scripts/`) |

Le TP se termine à 16h30 : la clôture (QCM du jour 4, formulaires, tour de table) occupe les 30 dernières minutes. Ce qui n'est pas fini à 16h30 reste dans la check-list.

## L'incident

> Vendredi, 15h30. Gwenaëlle Le Bihan sort d'une réunion avec les associés : « On a signé. Brumea rachète le cabinet de Saint-Malo. Trois personnes, Tiphaine Le Moal qui le dirige, Goulven Briand et Clémence Rolland. Ils commencent lundi à 8h30. » Inès ajoute : « Et l'assureur veut que tout soit conforme dès le premier jour : MFA, accès conditionnel, pas d'administrateur permanent. » Yannick ouvre une check-list.

## Objectifs

Refaire seul, de bout en bout, ce que la formation a construit, pour un nouveau cabinet :

- l'AD : une OU et trois comptes ;
- la synchronisation vers Entra ID ;
- un groupe dynamique, les licences par groupe ;
- la MFA et l'accès conditionnel ;
- une délégation juste-à-temps (PIM) sur une unité administrative ;
- l'accès à une application ;
- une vérification automatique : `scripts/verifier-cabinet.ps1`, qui affiche `OK` ou `ÉCHEC` pour chaque point.

## Point de départ

Sur SRV01, connecté en `BRUMEA\Administrateur`, dans **PowerShell 7 en tant qu'administrateur** :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-13-atelier-synthese
$NN      = "01"
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "User.ReadWrite.All", "Group.ReadWrite.All", "Directory.Read.All", `
    "AdministrativeUnit.ReadWrite.All", "RoleManagement.ReadWrite.Directory", "RoleEligibilitySchedule.ReadWrite.Directory", `
    "AppRoleAssignment.ReadWrite.All", "Application.Read.All", "Policy.Read.All", "UserAuthenticationMethod.ReadWrite.All"
Import-Module ActiveDirectory
Get-Content tp\13-atelier-synthese\saint-malo.csv
```

**Résultat attendu** : les trois futurs salariés, avec les mêmes colonnes que `donnees/annuaire-ad.csv`.

Dans `tp/13-atelier-synthese/` : `check-list.md` (à cocher au fil de l'atelier), `saint-malo.csv`, et le squelette de `verifier-cabinet.ps1`. `scripts/` contient tous les scripts de la formation.

> **Mode atelier.** Les étapes 2 et 3 donnent les commandes. Les étapes 4 à 7 donnent l'objectif et l'indice du TP où vous l'avez déjà fait : à vous d'écrire la commande ou de retrouver le chemin dans le portail. La correction contient tout. Si vous êtes bloqué plus de 3 minutes sur un point, notez-le dans la check-list et passez au suivant : `verifier-cabinet.ps1` vous dira ce qui manque.

## Étapes

### Étape 1 – Lire la check-list (3 min)

```powershell
Get-Content tp\13-atelier-synthese\check-list.md
```

Ouvrez-la dans le Bloc-notes (`notepad tp\13-atelier-synthese\check-list.md`) et gardez-la ouverte : remplacez `[ ]` par `[x]` à chaque point terminé.

### Étape 2 – L'OU et les comptes dans l'AD (8 min)

```powershell
$OuCabinets = "OU=Cabinets,OU=Brumea,DC=brumea,DC=local"
New-ADOrganizationalUnit -Server DC01 -Name "SaintMalo" -Path $OuCabinets -ProtectedFromAccidentalDeletion $true
$mdp = ConvertTo-SecureString "Brumea-Lab-2026!" -AsPlainText -Force
Import-Csv tp\13-atelier-synthese\saint-malo.csv -Encoding UTF8 | ForEach-Object {
    New-ADUser -Server DC01 -Name "$($_.prenom) $($_.nom)" -GivenName $_.prenom -Surname $_.nom -SamAccountName $_.sam `
        -UserPrincipalName "$($_.sam)@$Domaine" -DisplayName "$($_.prenom) $($_.nom)" -EmailAddress "$($_.sam)@$Domaine" `
        -Department $_.service -Title $_.fonction -Office $_.cabinet -Company "Brumea" `
        -Path "OU=SaintMalo,$OuCabinets" -AccountPassword $mdp -Enabled $true
}
Get-ADUser -Server DC01 -SearchBase "OU=SaintMalo,$OuCabinets" -Filter * -Properties Office, Department |
    Select-Object SamAccountName, UserPrincipalName, Office, Department, Enabled
```

**Résultat attendu** : trois comptes, UPN en `@brumeaNN.<domaine-du-lab>` (pas `@brumea.local` : leçon du TP 04), `Office` = `Saint-Malo`, `Enabled` = `True`.

> Les comptes sont créés directement avec le bon suffixe UPN et l'attribut **Bureau** : c'est lui qui alimentera le groupe dynamique et l'unité administrative.

### Étape 3 – La synchronisation (7 min)

Au TP 04, le filtrage d'Entra Connect a été réglé par OU. Vérifiez que `SaintMalo` est incluse :

1. Sur SRV01, lancez **Microsoft Entra Connect** (icône du bureau) > **Configurer** > **Personnaliser les options de synchronisation** > **Suivant**.
2. Connectez-vous avec `admin@brumeaNN.onmicrosoft.com` > **Suivant** > **Suivant** (annuaires connectés).
3. **Filtrage des domaines et des unités d'organisation** : dépliez `brumea.local` > `Brumea` > `Cabinets`. `SaintMalo` doit être cochée. Si elle ne l'est pas, cochez-la.
4. **Suivant** jusqu'à **Prêt à configurer**, laissez **Démarrer le processus de synchronisation une fois la configuration terminée** coché > **Configurer** > **Quitter**.

Si l'assistant n'a rien changé, lancez une synchronisation delta vous-même, puis vérifiez dans Entra ID (une à deux minutes après) :

```powershell
powershell.exe -NoProfile -Command "Import-Module ADSync; Start-ADSyncSyncCycle -PolicyType Delta"
Get-MgUser -Filter "officeLocation eq 'Saint-Malo'" -ConsistencyLevel eventual -CountVariable nb `
    -Property DisplayName, UserPrincipalName, OnPremisesSyncEnabled | Select-Object DisplayName, UserPrincipalName, OnPremisesSyncEnabled
```

**Résultat attendu** : `Result : Success`, puis les trois comptes avec `OnPremisesSyncEnabled` = `True`.

**Q1** – `SaintMalo` était-elle déjà cochée ? Pourquoi ? Dans quel cas un nouveau cabinet **ne** serait **pas** synchronisé automatiquement ?

### Étape 4 – Le groupe dynamique, les licences (5 min)

Objectif : un groupe de sécurité **dynamique** `DYN-Cabinet-SaintMalo`, règle `(user.physicalDeliveryOfficeName -eq "Saint-Malo")`.

> **Indice** : TP 02, `DYN-Tous-Comptables` en PowerShell (`New-MgGroup … -GroupTypes "DynamicMembership" -MembershipRule … -MembershipRuleProcessingState "On"`).

Puis vérifiez, sans rien faire de plus, que les trois comptes ont reçu la licence P2 par `LIC-Entra-P2` (**Utilisateurs** > le compte > **Licences** : **Hérité de LIC-Entra-P2**), et que Clémence Rolland est entrée dans `DYN-Paie`.

**Q2** – Qu'avez-vous eu à faire pour la licence, et pour que Clémence ait l'accès conditionnel du service Paie (`CA005`) ? Que retenez-vous de la différence entre « attribué » et « dynamique » ?

### Étape 5 – MFA et accès conditionnel (6 min)

Objectif : Tiphaine Le Moal inscrit Microsoft Authenticator dès son premier jour, et les trois comptes sont couverts par `CA002-Tous-MFA-Utilisateurs`.

1. Créez un TAP d'une heure pour Tiphaine (indice : TP 09, fonction `Nouveau-Tap`, à recoller dans la session), et connectez-vous en InPrivate à <https://mysignins.microsoft.com/security-info> avec son UPN et le TAP. **+ Ajouter une méthode de connexion** > **Microsoft Authenticator** : inscrivez votre téléphone.
2. **What If** (TP 07) : utilisateur `Goulven Briand`, ressource `Office 365`, pays `France`. `CA002` doit apparaître dans **Stratégies qui s'appliqueront**. Refaites avec `Clémence Rolland` : `CA005` (rapport uniquement) aussi.

**Q3** – Avez-vous modifié `CA002` pour y inclure Saint-Malo ? Pourquoi ? Dans quel cas aurait-il fallu le faire ?

### Étape 6 – Délégation juste-à-temps sur une unité administrative (9 min)

Objectif : une unité administrative **dynamique** `UA-Cabinet-SaintMalo` (règle `(user.physicalDeliveryOfficeName -eq "Saint-Malo")`), et Tiphaine Le Moal **éligible** (PIM, pas active) au rôle **Administrateur d'utilisateurs** sur cette seule UA, pour 90 jours.

> **Indices** : TP 09, étape 4 (l'UA, dans le portail) ; TP 11, étape 4 (`New-MgRoleManagementDirectoryRoleEligibilityScheduleRequest`), avec `directoryScopeId = "/administrativeUnits/<Id de l'UA>"` au lieu de `"/"`. L'identifiant du rôle Administrateur d'utilisateurs : `fe930be7-5e62-47db-91af-98c3a49a38b1`.

Dans le portail, **Privileged Identity Management** > **Rôles Microsoft Entra** > **Attributions** > **Attributions éligibles** : Tiphaine, **Administrateur d'utilisateurs**, colonne **Étendue** : `UA-Cabinet-SaintMalo`.

**Q4** – Pourquoi une attribution **éligible** à portée d'**UA** plutôt qu'une attribution active à portée du tenant ? Que verra Tiphaine lundi matin dans **Mes rôles** ?

### Étape 7 – L'application (4 min)

Objectif : les trois salariés de Saint-Malo accèdent au **Microsoft Entra SAML Toolkit** (TP 10), par leur groupe dynamique.

> **Indice** : TP 10, étape 2, point 7 (**Applications d'entreprise** > **Microsoft Entra SAML Toolkit** > **Utilisateurs et groupes**).

### Étape 8 – Le script `verifier-cabinet.ps1` (10 min)

```powershell
Copy-Item tp\13-atelier-synthese\verifier-cabinet.ps1 scripts\
.\scripts\verifier-cabinet.ps1 -Domaine $Domaine
```

**Résultat attendu** : une ligne par point de contrôle, `[OK]` en vert ou `[ÉCHEC]` en rouge avec la raison. Les points 1 à 6 sont écrits ; les points 7 à 10 échouent avec le message `TODO : …` tant que vous ne les avez pas écrits.

Ouvrez `scripts\verifier-cabinet.ps1` dans le Bloc-notes et écrivez les quatre tests manquants (chacun tient en 3 à 6 lignes ; inspirez-vous des tests 5 et 6) :

| Test | Ce qu'il vérifie | Commande utile |
|------|------------------|----------------|
| 7 | le responsable a une méthode de MFA inscrite | `Get-MgUserAuthenticationMethod -UserId …` (un type autre que `passwordAuthenticationMethod` et `temporaryAccessPassAuthenticationMethod`) |
| 8 | `UA-Cabinet-<Cabinet>` existe et contient les comptes | `Get-MgDirectoryAdministrativeUnit`, `Get-MgDirectoryAdministrativeUnitMember` |
| 9 | le responsable est éligible Administrateur d'utilisateurs sur l'UA | `Get-MgRoleManagementDirectoryRoleEligibilitySchedule -Filter "principalId eq '…'"` |
| 10 | le groupe du cabinet est affecté au SAML Toolkit | `Get-MgServicePrincipalAppRoleAssignedTo` |

Relancez jusqu'à ce que tout soit `[OK]`. Un `[ÉCHEC]` qui vient du tenant (et pas du script) se corrige dans le tenant, pas dans le script.

**Q5** – Le script se termine par `exit 1` s'il reste un échec. À quoi cela sert-il, si on le lance depuis une tâche planifiée ou un pipeline ?

### Étape 9 – Bilan (3 min)

Relisez la check-list : chaque point est coché, ou noté « reste à faire » avec la raison. Lancez une dernière fois :

```powershell
.\scripts\verifier-cabinet.ps1 -Domaine $Domaine
.\scripts\exporter-politiques-ac.ps1
```

## Questions de fin

6. Gwenaëlle demande : « Lundi 8h30, que se passe-t-il quand Goulven allume son poste ? » Racontez, de la saisie de son mot de passe à l'ouverture du SAML Toolkit.
7. L'assureur relit le dossier. En cinq lignes, qu'est-ce que Brumea peut maintenant lui répondre sur la MFA, l'accès conditionnel, les administrateurs et les journaux ?
8. Qu'est-ce qui reste à faire avant la prochaine saison fiscale (citez trois chantiers vus en évocation pendant la formation) ?

## Fin du TP

C'est la fin de la formation. Ne supprimez rien dans le tenant ni dans l'AD : le formateur réinitialise le lab. Si vous voulez garder votre travail, poussez-le sur votre propre dépôt (`scripts/`, `ac/`), jamais `config.env` ni `secours.txt`.

## Bonus

- Relancez `.\scripts\verifier-cabinet.ps1 -Cabinet Vannes -Bureau Vannes -Responsable s.daniel -Domaine $Domaine` : quels points échouent, et pourquoi est-ce normal ?
- Ajoutez au script un test 11 : aucun des trois comptes n'est à risque (`Get-MgRiskyUser`, TP 08).
- Écrivez `scripts/creer-cabinet.ps1`, qui fait les étapes 2, 4, 6 et 7 à partir d'un CSV et d'un nom de cabinet : le prochain rachat prendra cinq minutes.
