# Correction du TP 03 – AD DS et stratégies de groupe

Fichier corrigé : `solutions/03-ad-ds-gpo/scripts/rapport-gpo.ps1`, à copier à la racine dans `scripts/`. Pour comparer (sur SRV01) : `git diff --no-index solutions\03-ad-ds-gpo\scripts\rapport-gpo.ps1 scripts\rapport-gpo.ps1`.

Pour remettre les GPO dans l'état attendu en fin de TP, en une fois (sur DC01, Windows PowerShell administrateur, après le bloc du point de départ) :

```powershell
Get-ADComputer PC01 | Move-ADObject -TargetPath $Lorient
Set-GPPermission -Name GPO-Verrouillage-Ecran -TargetName $UA -TargetType Group -PermissionLevel GpoApply -Replace | Out-Null
Set-GPPermission -Name GPO-Verrouillage-Ecran -TargetName GG-Postes-Lorient -TargetType Group -PermissionLevel None -Replace | Out-Null
if (-not ((Get-GPInheritance -Target $Lorient).GpoLinks | Where-Object DisplayName -eq GPO-Verrouillage-Ecran)) { New-GPLink -Name GPO-Verrouillage-Ecran -Target $Lorient | Out-Null }
Remove-GPLink -Name GPO-Verrouillage-Ecran -Target $Postes -ErrorAction SilentlyContinue | Out-Null
Set-GPRegistryValue -Name GPO-Verrouillage-Ecran -Key "HKLM\Software\Policies\Microsoft\Windows\System" -ValueName UserPolicyMode -Type DWord -Value 1 | Out-Null
Set-GPInheritance -Target $Lorient -IsBlocked No | Out-Null
```

## Déroulé attendu

| Heure | Étape | Point de contrôle |
|-------|-------|-------------------|
| 9h40 | Point de départ | Windows PowerShell administrateur sur DC01, `\\srv01\c$\formation` |
| 9h45 | 1. PC01 à Lorient | `CN=PC01,OU=Lorient,…` |
| 9h50 | 2. Diagnostic | groupe vide vu ; `gpresult` : refusé (sécurité), absent côté utilisateur |
| 10h05 | 3. Correction | `ScreenSaveTimeOut 600` dans `HKCU` sur PC01 |
| 10h25 | 4. Magasin central | `msedge.admx` dans `PolicyDefinitions` sur SYSVOL |
| 10h37 | 5. GPO Edge | `edge://policy` sur PC01 : 4 stratégies OK |
| 10h45 | pause | |
| 11h00 | 6. LSDOU | blocage puis application forcée vus, puis retirés |
| 11h12 | 7. Script | `Aucune alerte.`, puis l'alerte « groupe vide » sur le piège remis |
| 11h25 | 8. Jonction hybride | paramètre « Non configuré » vu |
| 11h30 | fin | théorie du chapitre 5 |

## Réponses

**Q1.** Deux causes cumulées :
1. **Filtrage de sécurité** : seul `GG-Postes-Lorient` a le droit **Appliquer** (`GpoApply`), et ce groupe est vide. Personne n'applique la GPO : `Refusé (Sécurité)`.
2. **Paramètres du mauvais côté** : les réglages d'écran de veille sont des paramètres **utilisateur**, mais la GPO est liée à l'OU des **ordinateurs** (`Postes`). Les paramètres utilisateur d'une GPO s'appliquent aux utilisateurs dont le compte est dans l'OU liée ; or aucun compte d'utilisateur n'est dans `Postes` (ils sont dans `Cabinets`, `Siege`, `CN=Users`). C'est pour cela que la GPO n'apparaît même pas dans la partie utilisateur de `gpresult` : elle n'est pas dans la liste des GPO candidates pour cet utilisateur. Même avec un filtrage correct, elle n'aurait verrouillé aucun écran.

**Q2.** Pour appliquer une GPO, il faut **Lire** et **Appliquer**. Depuis le correctif MS16-072 (2016), les postes lisent les GPO utilisateur dans le contexte de sécurité de l'**ordinateur** : si les ordinateurs (membres d'Utilisateurs authentifiés) n'ont pas `GpoRead`, la GPO est ignorée sans message clair, même pour les utilisateurs qui ont `GpoApply`. Retirer complètement Utilisateurs authentifiés est l'erreur classique du filtrage de sécurité.

**Q3.**
1. Les paramètres sont côté utilisateur. Avec le traitement en boucle, c'est le compte de l'**utilisateur** qui doit avoir le droit Appliquer : un groupe d'ordinateurs ne laisserait toujours rien passer côté utilisateur.
2. Un ordinateur ne prend en compte un nouveau groupe qu'au **redémarrage** : son jeton Kerberos est obtenu au démarrage. Il aurait fallu redémarrer chaque poste (ou purger les tickets du compte ordinateur : `klist -li 0x3e7 purge`, puis `gpupdate /force`).
De plus, un groupe à tenir à jour à la main est une source d'oubli (c'est exactement la panne) ; la liaison à l'OU suit automatiquement le placement des postes.

**Q4.** **Fusion** : l'utilisateur reçoit ses GPO habituelles (celles de son OU) **puis** celles de l'OU de l'ordinateur ; en cas de conflit, celles de l'ordinateur gagnent. **Remplacer** : l'utilisateur ne reçoit **que** les GPO utilisateur de l'OU de l'ordinateur ; ses GPO habituelles sont ignorées. Pour une borne en accès public, on choisit **Remplacer** : on veut un environnement verrouillé identique pour tous, quel que soit le compte (par exemple, pas de lecteurs réseau personnels).

**Q5.** SYSVOL est répliqué automatiquement entre tous les contrôleurs de domaine (DFS-R). Le magasin central est donc présent sur chaque DC, et toute console GPMC du domaine l'utilise, quel que soit le DC auquel elle se connecte. Un nouveau modèle ajouté une fois est vu par tous les administrateurs. Les modèles ne servent qu'à l'**édition** : les postes, eux, lisent seulement les valeurs de registre écrites dans la GPO (`Registry.pol`).

**Q6.** Oui : `Set-GPRegistryValue` écrit des valeurs de registre dans la GPO, sans avoir besoin du modèle. Les postes les auraient appliquées pareil. Mais l'éditeur de GPO et le rapport les auraient affichées dans **Paramètres supplémentaires du Registre**, sans libellé ni explication, et sans possibilité de les modifier dans l'interface. Le modèle ADMX apporte l'interface (libellés, aide, valeurs possibles), pas le comportement.

**Q7.** **L**ocal (la stratégie locale du poste), **S**ite, **D**omaine, **O**U (de la plus haute à la plus proche de l'objet). La dernière appliquée gagne : la GPO liée à l'OU la plus proche l'emporte. Sur PC01, le délai vaut **10 minutes** (Lorient), sauf si la GPO de domaine est en application forcée : elle passerait alors devant, et ce serait 15 minutes.

**Q8.** Oui. La stratégie de mot de passe et de verrouillage des **comptes du domaine** (stratégies de comptes) n'est lue qu'au niveau du domaine, par les contrôleurs de domaine qui stockent les comptes. Bloquer l'héritage sur une OU n'y change rien pour les comptes du domaine. Seuls les comptes **locaux** des postes de Lorient perdaient la stratégie. Pour des règles différentes selon les populations, on utilise des **stratégies de mot de passe affinées** (PSO, `New-ADFineGrainedPasswordPolicy`), appliquées à des groupes.

**Q9.** Le **déploiement ciblé** sert à contrôler qui devient joint hybride, et quand : en écrivant `TenantId` et `TenantName` dans `HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\CDJ\AAD` par une GPO liée à une OU pilote (par exemple `Postes/Lorient`), et sans créer le SCP dans l'AD (ou après l'avoir supprimé). Yannick commencerait par quelques postes, vérifierait l'impact (accès conditionnel, Intune, applications), puis élargirait. Avec le SCP, **tous** les postes Windows 10/11 du domaine dans le périmètre de synchronisation tentent de s'inscrire.

**Q10.** Un poste joint à Entra ID seulement ne lit pas les GPO. Ses réglages viennent d'**Intune** (gestion des appareils) : profils de configuration (catalogue de paramètres, dont « Verrouillage de l'écran » et les stratégies Edge, issues des mêmes ADMX), stratégies de conformité. L'**analyse de stratégie de groupe** d'Intune importe une GPO existante et dit quels paramètres ont un équivalent.

**Q11.** Par l'**audit** : activer l'audit des modifications du service d'annuaire (stratégie d'audit avancée, catégorie Accès DS, sous-catégorie **Auditer les modifications du service d'annuaire**) sur les DC, puis lire les événements 5136, 5137, 5141 du journal Sécurité (qui a changé quel attribut, sur quel objet : GPO, liaison `gPLink`, déplacement d'ordinateur). Et, pour les GPO, garder des sauvegardes (`Backup-GPO -All`) et des rapports réguliers (`rapport-gpo.ps1`) pour comparer. Les GPO ne gardent pas d'historique par elles-mêmes. Côté cloud, le journal d'audit d'Entra ID répond à cette question (TP 12).

## Le script corrigé

```powershell
$appliquer = @(Get-GPPermission -Guid $gpo.Id -All -Domain $domaine | Where-Object Permission -eq "GpoApply")
…
foreach ($a in $appliquer | Where-Object { $_.Trustee.SidType -eq "Group" }) {
    try {
        $membres = @(Get-ADGroupMember -Identity $a.Trustee.Sid.Value)
        if (-not $membres.Count) { $alertes += "filtrée sur le groupe vide $($a.Trustee.Name)" }
    } catch {
        # groupe intégré ou d'un autre domaine : on ne sait pas compter ses membres, on ne dit rien
    }
}
```

`Trustee.SidType` vaut `Group` pour un groupe de domaine, `WellKnownGroup` pour Utilisateurs authentifiés ou ENTERPRISE DOMAIN CONTROLLERS : on ne teste que les premiers. `Get-ADGroupMember` accepte un SID, ce qui évite les problèmes de nom et de langue.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| `Set-Location \\srv01\c$\formation` : accès refusé | session ouverte avec un compte local de DC01 | se reconnecter en `BRUMEA\Administrateur` |
| `.\scripts\rapport-gpo.ps1` : « l'exécution de scripts est désactivée » ou « n'est pas signé » | stratégie d'exécution, script sur un partage réseau | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force` |
| Les accents s'affichent mal dans Windows PowerShell 5.1 | fichier enregistré en UTF-8 sans BOM : Windows PowerShell 5.1 le lit alors en ANSI | `rapport-gpo.ps1` est fourni en UTF-8 avec BOM ; si vous l'avez réenregistré, choisir l'encodage « UTF-8 avec BOM » dans le Bloc-notes |
| `Set-GPPermission` : `Trustee … could not be found` | nom en anglais sur un DC en français (ou l'inverse) | utiliser `$UA` calculé à partir du SID `S-1-5-11` |
| `gpresult` côté utilisateur : toujours rien après la correction | traitement en boucle pas encore actif lors du premier `gpupdate` | second `gpupdate /force`, ou déconnexion/reconnexion |
| `gpresult` : « L'utilisateur n'a pas de données RSoP » | invite de commandes non administrateur pour `/scope:computer`, ou session pas encore ouverte | lancer `cmd` en administrateur |
| Edge n'affiche pas la stratégie | `gpupdate` pas fait, ou Edge déjà ouvert | `gpupdate /force`, fermer toutes les fenêtres Edge, `edge://policy` > **Recharger les stratégies** |
| L'éditeur ne montre plus les modèles Windows | magasin central créé avec les seuls fichiers Edge | copier `C:\Windows\PolicyDefinitions\*` dans le magasin |
| Le nœud Microsoft Edge n'apparaît pas | `.adml` manquant pour la langue de l'éditeur | copier aussi `en-US` (ou la langue de DC01) |
| `Expand-Archive` : fichier introuvable | téléchargement raté à la préparation | télécharger « Microsoft Edge policy templates » depuis la page Edge Entreprise de Microsoft, ou demander le fichier au formateur |

## Bonus

Le filtre WMI `Version LIKE "10.0.2%"` correspond à Windows 11 (build 22000 et plus) ; `ProductType = 1` exclut les serveurs. `gpresult /h` montre, pour chaque paramètre, la **GPO gagnante**. Pour une GPO vide : `-not $xml.GPO.Computer.ExtensionData -and -not $xml.GPO.User.ExtensionData`.
