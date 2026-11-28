# TP 03 – AD DS et stratégies de groupe

| Durée | Branche | Correction |
|-------|---------|------------|
| 95 min (jour 2 : 65 min de 9h40 à 10h45, pause, puis 30 min de 11h00 à 11h30) | `tp-03-ad-ds-gpo` | `solutions/03-ad-ds-gpo/` (`README.md` et `scripts/rapport-gpo.ps1`) |

## L'incident

> Mardi, 9h. L'assureur a fait un audit surprise au cabinet de Lorient : trois postes restés déverrouillés pendant la pause déjeuner, dont un avec un dossier client ouvert. Yannick Morvan est formel : « La GPO de verrouillage existe depuis des années, je l'ai vérifiée hier. » Et Inès voudrait imposer la page d'accueil d'Edge, mais Yannick ne trouve pas les réglages d'Edge dans la console GPO.

## Objectifs

- Diagnostiquer une GPO qui ne s'applique pas : `gpresult`, `Get-GPPermission`, `Get-GPInheritance`.
- Comprendre le filtrage de sécurité, la liaison à une OU et le traitement en boucle (loopback).
- Appliquer l'ordre LSDOU, le blocage d'héritage et l'application forcée.
- Créer le magasin central des modèles ADMX et y ajouter les modèles Edge.
- Écrire `scripts/rapport-gpo.ps1`, qui repère ce genre de piège.
- Savoir quelle GPO intervient dans la jonction hybride du TP 05.

## Point de départ

Sur **SRV01**, dans **PowerShell 7** :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-03-ad-ds-gpo
```

Puis ouvrez une session Bureau à distance sur **DC01** (`10.10.0.10`) avec `BRUMEA\Administrateur`. **Tout le TP se fait sur DC01**, sauf les vérifications sur PC01, indiquées explicitement. Sur DC01, ouvrez **Windows PowerShell** en administrateur (clic droit > **Exécuter en tant qu'administrateur**) : les modules `ActiveDirectory` et `GroupPolicy` y sont natifs.

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force
Set-Location \\srv01\c$\formation
$Postes  = "OU=Postes,OU=Brumea,DC=brumea,DC=local"
$Lorient = "OU=Lorient,$Postes"
$UA = (New-Object System.Security.Principal.SecurityIdentifier "S-1-5-11").Translate([System.Security.Principal.NTAccount]).Value.Split("\")[-1]
$UA
```

**Résultat attendu** : le prompt affiche `PS Microsoft.PowerShell.Core\FileSystem::\\srv01\c$\formation>` (le dépôt de SRV01, vu depuis DC01) ; `$UA` vaut `Utilisateurs authentifiés` ou `Authenticated Users` selon la langue de DC01. On s'en sert pour ne pas dépendre de la langue.

## Étape 1 – Faire de PC01 un poste de Lorient (5 min)

PC01 a été joint au domaine dans l'OU des postes de Rennes. Pour reproduire l'incident, déplacez-le dans celle de Lorient :

```powershell
Get-ADComputer -Filter * -SearchBase $Postes | Select-Object Name, DistinguishedName
Get-ADComputer PC01 | Move-ADObject -TargetPath $Lorient
Get-ADComputer PC01 | Select-Object DistinguishedName
```

**Résultat attendu** : avant, `LOR-PC01`, `LOR-PC02`, `LOR-PC03` dans `OU=Lorient` et `PC01` dans `OU=Rennes` ; après, `CN=PC01,OU=Lorient,OU=Postes,OU=Brumea,DC=brumea,DC=local`. PC01 reste à Lorient pour la suite de la formation.

## Étape 2 – Observer et diagnostiquer (15 min)

**Ce que contient la GPO :**

```powershell
Get-GPO -Name GPO-Verrouillage-Ecran | Select-Object DisplayName, GpoStatus, Description, ModificationTime
Get-GPOReport -Name GPO-Verrouillage-Ecran -ReportType Html -Path C:\lab\gpo-verrouillage.html
Start-Process C:\lab\gpo-verrouillage.html
```

Dans le rapport, ouvrez **Paramètres** (cliquez sur **afficher tout**). **Résultat attendu** : les paramètres sont sous **Configuration utilisateur** > **Modèles d'administration** > **Panneau de configuration/Personnalisation** : écran de veille activé, protégé par mot de passe, délai 600 secondes. **Configuration ordinateur** : aucun paramètre. Notez les sections **Liaisons** et **Filtrage de sécurité**.

**Où elle est liée, et pour qui :**

```powershell
(Get-GPInheritance -Target $Lorient).InheritedGpoLinks | Select-Object Order, DisplayName, Target, Enforced
Get-GPPermission -Name GPO-Verrouillage-Ecran -All | Select-Object @{ n = "Qui"; e = { $_.Trustee.Name } }, @{ n = "Type"; e = { $_.Trustee.SidType } }, Permission
Get-ADGroupMember GG-Postes-Lorient
```

**Résultat attendu** : PC01 hérite bien de `GPO-Verrouillage-Ecran` (liée à `OU=Postes`) et de `Default Domain Policy`. `$UA` n'a que `GpoRead`, `GG-Postes-Lorient` a `GpoApply`. La troisième commande n'affiche **rien** : le groupe est vide.

**Ce que voit PC01.** Ouvrez une session Bureau à distance sur **PC01** (`10.10.0.30`) avec `BRUMEA\Administrateur`, ouvrez une invite de commandes, puis :

```
gpupdate /force
gpresult /r /scope:computer
gpresult /r /scope:user
```

**Résultat attendu** :
- partie ordinateur : `GPO-Verrouillage-Ecran` figure dans la liste des objets **non appliqués parce qu'ils ont été filtrés**, avec **Filtrage : Refusé (Sécurité)** ;
- partie utilisateur : `GPO-Verrouillage-Ecran` n'apparaît **nulle part**, ni appliquée, ni filtrée.

Fermez la session PC01 (Déconnexion) et revenez sur DC01.

**Q1** – Expliquez les deux raisons pour lesquelles l'écran ne se verrouille pas. Pourquoi la GPO n'apparaît-elle même pas dans la partie utilisateur de `gpresult` ?

**Q2** – Pourquoi `$UA` garde-t-il quand même le droit `GpoRead` sur la GPO ? Que se passerait-il sans lui ?

## Étape 3 – Corriger (20 min)

Le plus simple et le plus lisible : cibler par la **liaison** (l'OU de Lorient), pas par un groupe ; rendre le droit d'appliquer à tous les utilisateurs authentifiés ; et dire aux postes de Lorient d'appliquer aussi les paramètres utilisateur de leurs GPO, avec le **traitement en boucle** (loopback) en mode **Fusion**.

```powershell
# 1. Filtrage : tout le monde peut appliquer, le groupe vide ne sert plus
Set-GPPermission -Name GPO-Verrouillage-Ecran -TargetName $UA -TargetType Group -PermissionLevel GpoApply -Replace | Out-Null
Set-GPPermission -Name GPO-Verrouillage-Ecran -TargetName GG-Postes-Lorient -TargetType Group -PermissionLevel None -Replace | Out-Null

# 2. Liaison : sur l'OU de Lorient seulement
New-GPLink -Name GPO-Verrouillage-Ecran -Target $Lorient | Out-Null
Remove-GPLink -Name GPO-Verrouillage-Ecran -Target $Postes | Out-Null

# 3. Traitement en boucle, mode Fusion (1 = Fusion, 2 = Remplacer)
Set-GPRegistryValue -Name GPO-Verrouillage-Ecran -Key "HKLM\Software\Policies\Microsoft\Windows\System" -ValueName UserPolicyMode -Type DWord -Value 1 | Out-Null

Get-GPPermission -Name GPO-Verrouillage-Ecran -All | Where-Object Permission -eq GpoApply | ForEach-Object { $_.Trustee.Name }
(Get-GPInheritance -Target $Lorient).InheritedGpoLinks | Select-Object Order, DisplayName, Target
```

**Résultat attendu** : `GpoApply` pour `$UA` seulement ; en tête des liaisons héritées par Lorient, `GPO-Verrouillage-Ecran` sur `brumea.local/Brumea/Postes/Lorient`.

Ouvrez la console **Gestion de stratégie de groupe** (`gpmc.msc`), clic droit sur `GPO-Verrouillage-Ecran` > **Modifier**. Vérifiez : **Configuration ordinateur > Stratégies > Modèles d'administration > Système > Stratégie de groupe > Configurer le mode de traitement par bouclage de la stratégie de groupe utilisateur** = **Activé**, mode **Fusionner**. Fermez l'éditeur.

**Vérifiez sur PC01** (Bureau à distance, `BRUMEA\Administrateur`, invite de commandes) :

```
gpupdate /force
gpupdate /force
gpresult /r /scope:user
reg query "HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop"
```

Le premier `gpupdate` active le traitement en boucle côté ordinateur, le second en profite côté utilisateur (ou bien : déconnexion puis reconnexion).

**Résultat attendu** : dans la partie utilisateur, `GPO-Verrouillage-Ecran` est dans **Objets de stratégie de groupe appliqués** ; `reg query` montre `ScreenSaveActive 1`, `ScreenSaverIsSecure 1`, `ScreenSaveTimeOut 600`. Déconnectez-vous de PC01.

**Q3** – Pourquoi ne pas simplement ajouter PC01 et les `LOR-PC0x` au groupe `GG-Postes-Lorient` ? Donnez deux raisons, dont une liée au redémarrage.

**Q4** – Mode **Fusion** ou **Remplacer** : quelle différence ? Lequel choisir pour un poste partagé en accès public (une borne à l'accueil d'un cabinet) ?

## Étape 4 – Le magasin central des modèles ADMX (12 min)

Yannick ne voit pas les réglages d'Edge parce que les modèles d'administration d'Edge (fichiers `.admx` et `.adml`) ne sont pas installés. On les met dans le **magasin central**, sur SYSVOL : tous les administrateurs et tous les DC verront les mêmes modèles.

```powershell
$Magasin = "\\brumea.local\SYSVOL\brumea.local\Policies\PolicyDefinitions"
Test-Path $Magasin
```

**Résultat attendu** : `False` : il n'y a pas encore de magasin central ; chaque console utilise les modèles locaux de sa machine (`C:\Windows\PolicyDefinitions`).

```powershell
Copy-Item C:\Windows\PolicyDefinitions $Magasin -Recurse
Expand-Archive C:\lab\admx\MicrosoftEdgePolicyTemplates.zip -DestinationPath C:\lab\admx\edge -Force
$Admx = (Get-ChildItem C:\lab\admx\edge -Recurse -Filter msedge.admx | Select-Object -First 1).DirectoryName
$Admx
Copy-Item "$Admx\*.admx" $Magasin
foreach ($langue in "fr-FR", "en-US") {
    New-Item -ItemType Directory -Force "$Magasin\$langue" | Out-Null
    Copy-Item "$Admx\$langue\*.adml" "$Magasin\$langue"
}
Get-ChildItem $Magasin -Filter "msedge*.admx" | Select-Object Name
(Get-ChildItem $Magasin -Filter *.admx).Count
```

**Résultat attendu** : `$Admx` vaut `C:\lab\admx\edge\windows\admx` ; `msedge.admx`, `msedgeupdate.admx` et `msedgewebview2.admx` sont dans le magasin, avec environ 200 autres modèles Windows.

> **Piège – copier d'abord les modèles Windows.** Dès que le dossier `PolicyDefinitions` existe sur SYSVOL, la console n'utilise **plus que lui**. Si on n'y met que les fichiers Edge, tous les modèles Windows (écran de veille, bouclage, Defender…) disparaissent de l'éditeur. C'est pour cela qu'on copie d'abord `C:\Windows\PolicyDefinitions` en entier.

> Si `C:\lab\admx\MicrosoftEdgePolicyTemplates.zip` n'existe pas (téléchargement échoué à la préparation), prévenez le formateur.

**Q5** – Pourquoi le magasin central est-il dans SYSVOL ? Que se passe-t-il pour un autre DC du domaine ?

## Étape 5 – La GPO de la page d'accueil Edge (13 min)

```powershell
New-GPO -Name GPO-Edge-Page-Accueil -Comment "Edge : Brumea Dossiers au démarrage et en page d'accueil" | New-GPLink -Target $Postes | Out-Null
(Get-GPInheritance -Target $Lorient).InheritedGpoLinks | Select-Object Order, DisplayName, Target
```

**Résultat attendu** : `GPO-Edge-Page-Accueil` apparaît dans les liaisons héritées par Lorient, liée à `brumea.local/Brumea/Postes`.

Dans **Gestion de stratégie de groupe**, clic droit sur `GPO-Edge-Page-Accueil` > **Modifier**. Allez dans **Configuration ordinateur > Stratégies > Modèles d'administration**. Le nœud indique maintenant **Définitions de stratégies (fichiers ADMX) récupérées à partir du magasin central**. Ouvrez **Microsoft Edge > Démarrage, page d'accueil et page Nouvel onglet** et réglez :

| Paramètre (nom anglais entre parenthèses) | Valeur |
|-------------------------------------------|--------|
| Action à effectuer au démarrage (Action to take on startup) | **Activé**, **Ouvrir une liste d'URL** |
| Sites à ouvrir au démarrage du navigateur (Sites to open when the browser starts) | **Activé**, **Afficher…** : `http://srv01.brumea.local:8080/` |
| Configurer l'URL de la page d'accueil (Configure the home page URL) | **Activé**, `http://srv01.brumea.local:8080/` |
| Afficher le bouton Accueil sur la barre d'outils (Show Home button on toolbar) | **Activé** |

Fermez l'éditeur. Si vous ne trouvez pas un libellé, ces quatre lignes font exactement la même chose :

```powershell
$Cle = "HKLM\Software\Policies\Microsoft\Edge"
Set-GPRegistryValue -Name GPO-Edge-Page-Accueil -Key $Cle -ValueName RestoreOnStartup -Type DWord -Value 4 | Out-Null
Set-GPRegistryValue -Name GPO-Edge-Page-Accueil -Key "$Cle\RestoreOnStartupURLs" -ValueName "1" -Type String -Value "http://srv01.brumea.local:8080/" | Out-Null
Set-GPRegistryValue -Name GPO-Edge-Page-Accueil -Key $Cle -ValueName HomepageLocation -Type String -Value "http://srv01.brumea.local:8080/" | Out-Null
Set-GPRegistryValue -Name GPO-Edge-Page-Accueil -Key $Cle -ValueName ShowHomeButton -Type DWord -Value 1 | Out-Null
```

**Vérifiez sur PC01** (Bureau à distance) : `gpupdate /force`, puis ouvrez Edge et allez sur `edge://policy`.

**Résultat attendu** : `HomepageLocation`, `RestoreOnStartup`, `RestoreOnStartupURLs` et `ShowHomeButton`, **Source** : Plateforme, **État** : OK. Fermez et rouvrez Edge : il s'ouvre sur Brumea Dossiers. Déconnectez-vous de PC01.

**Q6** – Avant le magasin central, la commande `Set-GPRegistryValue` aurait-elle marché ? Qu'aurait montré l'éditeur de GPO ?

## Pause (10h45 – 11h00)

## Étape 6 – Ordre LSDOU, blocage d'héritage, application forcée (12 min)

Sur DC01, dans la même fenêtre (sinon, recollez le bloc du point de départ) :

```powershell
function Voir-Lorient { (Get-GPInheritance -Target $Lorient).InheritedGpoLinks | Format-Table Order, DisplayName, Target, Enforced -AutoSize }
Voir-Lorient
```

**Résultat attendu** : `1` `GPO-Verrouillage-Ecran` (Lorient), `2` `GPO-Edge-Page-Accueil` (Postes), `3` `Default Domain Policy` (domaine). L'ordre 1 est la priorité la plus forte : appliquée en dernier, elle gagne en cas de conflit.

Le responsable du cabinet de Lorient veut « ses propres réglages ». Bloquez l'héritage sur son OU :

```powershell
Set-GPInheritance -Target $Lorient -IsBlocked Yes | Out-Null
Voir-Lorient
```

**Résultat attendu** : il ne reste que `GPO-Verrouillage-Ecran`, liée directement à Lorient. `GPO-Edge-Page-Accueil` et même `Default Domain Policy` ne s'appliquent plus aux objets de Lorient.

Inès exige que la page d'accueil reste imposée partout :

```powershell
Set-GPLink -Name GPO-Edge-Page-Accueil -Target $Postes -Enforced Yes | Out-Null
Voir-Lorient
```

**Résultat attendu** : `GPO-Edge-Page-Accueil` revient, `Enforced` = `True`, **en ordre 1** : une liaison appliquée traverse le blocage et passe devant les liaisons non appliquées.

Remettez tout en état (les TP suivants partent de là) :

```powershell
Set-GPLink -Name GPO-Edge-Page-Accueil -Target $Postes -Enforced No | Out-Null
Set-GPInheritance -Target $Lorient -IsBlocked No | Out-Null
Voir-Lorient
```

**Résultat attendu** : les trois GPO, comme au début de l'étape.

**Q7** – Dans quel ordre s'appliquent les GPO (LSDOU) ? Si une GPO de domaine fixe l'écran de veille à 15 minutes et celle de Lorient à 10 minutes, que vaut le délai sur PC01 ?

**Q8** – Pendant le blocage d'héritage, la stratégie de mot de passe de `Default Domain Policy` s'appliquait-elle encore aux comptes de Lorient ? Pourquoi ?

## Étape 7 – Le script rapport-gpo.ps1 (13 min)

```powershell
Copy-Item tp\03-ad-ds-gpo\rapport-gpo.ps1 scripts\
notepad scripts\rapport-gpo.ps1
```

Remplacez les `throw "TODO : …"` : récupérer les permissions `GpoApply` de chaque GPO, et détecter un groupe de filtrage vide. Puis :

```powershell
.\scripts\rapport-gpo.ps1
```

**Résultat attendu** : un tableau de 4 GPO (`Default Domain Controllers Policy`, `Default Domain Policy`, `GPO-Edge-Page-Accueil`, `GPO-Verrouillage-Ecran`) avec leurs liaisons et leur filtrage, `Aucune alerte.`, puis les chemins d'un CSV et d'un rapport HTML dans `Documents\rapports-gpo`.

Prouvez que le script aurait trouvé la panne : remettez **temporairement** le piège, relancez, puis corrigez à nouveau.

```powershell
Set-GPPermission -Name GPO-Verrouillage-Ecran -TargetName GG-Postes-Lorient -TargetType Group -PermissionLevel GpoApply | Out-Null
.\scripts\rapport-gpo.ps1
Set-GPPermission -Name GPO-Verrouillage-Ecran -TargetName GG-Postes-Lorient -TargetType Group -PermissionLevel None -Replace | Out-Null
```

**Résultat attendu** : `GPO-Verrouillage-Ecran` avec l'alerte `filtrée sur le groupe vide GG-Postes-Lorient`, et `1 GPO à revoir : GPO-Verrouillage-Ecran`.

## Étape 8 – Les GPO et la jonction hybride (5 min)

Au TP 05, PC01 deviendra **joint hybride** : joint à l'AD et inscrit dans Entra ID. Côté GPO, il n'y a **rien à faire** : un poste Windows 10 ou 11 joint au domaine tente de s'inscrire tout seul (tâche planifiée `Automatic-Device-Join`), dès qu'il trouve dans l'AD le **point de connexion de service** (SCP) qui désigne le tenant. Entra Connect créera ce SCP au TP 05.

Vérifiez que personne n'a désactivé ce comportement : dans `gpmc.msc`, ouvrez `Default Domain Policy` > **Modifier** > **Configuration ordinateur > Stratégies > Modèles d'administration > Composants Windows > Inscription de l'appareil** (Device Registration) > **Inscrire les ordinateurs joints au domaine en tant qu'appareils**. **Résultat attendu** : **Non configuré** (le comportement par défaut, qui est l'inscription automatique). Fermez sans rien changer.

**Q9** – Une GPO peut aussi écrire directement le nom et l'ID du tenant dans le registre des postes (`HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\CDJ\AAD`), au lieu du SCP. Dans quel cas Yannick voudrait-il ce **déploiement ciblé** ?

## Questions de fin

**Q10** – Entra ID n'a pas de GPO. Que deviendront les réglages de verrouillage et de page d'accueil pour un portable **joint à Entra ID** (pas à l'AD) ?

**Q11** – Le TP a déplacé PC01 et modifié des GPO avec PowerShell. Comment Yannick saura-t-il, dans six mois, qui a changé quoi ?

## Fin du TP

Ne supprimez rien : PC01 reste dans `OU=Lorient`, `GPO-Verrouillage-Ecran` reste corrigée, `GPO-Edge-Page-Accueil` reste liée à `OU=Postes`, le magasin central reste en place. Vérifiez que le blocage d'héritage et l'application forcée sont bien retirés (fin de l'étape 6). Fermez les sessions sur PC01 et DC01. Le TP 04 se fait sur SRV01.

## Bonus

- Ajoutez un **filtre WMI** à `GPO-Edge-Page-Accueil` pour ne viser que Windows 11 : `SELECT * FROM Win32_OperatingSystem WHERE Version LIKE "10.0.2%" AND ProductType = 1`. Vérifiez sur PC01 avec `gpresult /r /scope:computer`.
- Sur PC01, `gpresult /h C:\lab\rsop.html` (créez `C:\lab` d'abord), puis ouvrez le rapport : quelle GPO a gagné pour chaque paramètre ?
- Ajoutez à `rapport-gpo.ps1` une alerte « liaison désactivée » et une alerte « GPO sans aucun paramètre » (rapport XML : `$xml.GPO.Computer.ExtensionData` et `$xml.GPO.User.ExtensionData` vides).
