# Guide d'installation du lab

Un lab par participant : **trois machines virtuelles Windows** et **un tenant Microsoft Entra ID** avec un abonnement Azure. Les noms et adresses ci-dessous sont utilisés tels quels dans tous les TP et les slides : s'ils changent, changez-les partout d'un coup.

## 1. Les machines

| Machine | Rôle | OS | IP | vCPU / RAM / disque |
|---------|------|----|----|---------------------|
| `DC01` | contrôleur de domaine `brumea.local` (NetBIOS `BRUMEA`), DNS | Windows Server 2022 | 10.10.0.10 | 2 / 4 Go / 60 Go |
| `SRV01` | serveur membre : Entra Connect Sync, agent Cloud Sync, connecteur de réseau privé (proxy d'application), Brumea Dossiers (port 8080), poste d'administration des TP | Windows Server 2022 (Expérience utilisateur) | 10.10.0.20 | 4 / 8 Go / 80 Go |
| `PC01` | poste joint au domaine, jonction hybride (TP 05) | Windows 11 Pro 23H2 ou plus | 10.10.0.30 | 2 / 4 Go / 64 Go |

Réseau `10.10.0.0/24` isolé par participant, passerelle avec **accès Internet sortant en HTTPS** (portails Microsoft, `login.microsoftonline.com`, `*.msappproxy.net`, PowerShell Gallery, GitHub). Accès des participants : Bureau à distance vers chaque VM.

Comptes : `BRUMEA\Administrateur` (DC01, SRV01), administrateur local sur PC01. Mot de passe du lab : `Brumea-Lab-2026!` (à changer si le lab est exposé).

## 2. Le tenant

| Élément | Valeur |
|---------|--------|
| Tenant | `brumeaNN.onmicrosoft.com` (NN = numéro du participant, 01 à 12) |
| Compte d'administration | `admin@brumeaNN.onmicrosoft.com`, **administrateur global** |
| Licences | essai **Microsoft Entra ID P2** (25 licences) ; Microsoft 365 E5 en essai si possible |
| Abonnement Azure | un abonnement (ou un groupe de ressources avec le rôle Propriétaire) : identités managées, RBAC Azure, Log Analytics |
| Domaine personnalisé | `brumeaNN.<domaine-du-lab>` : le formateur ajoute l'enregistrement TXT dans la zone DNS du lab au TP 01 |

Sans domaine personnalisé, tout fonctionne en `onmicrosoft.com` : le TP 01 le signale, et au TP 04 les UPN prennent le suffixe `brumeaNN.onmicrosoft.com`.

## 3. À demander à l'organisme (au moins trois semaines avant)

1. Les 3 VM par participant, avec les noms, IP et tailles ci-dessus, en Windows **sous licence** (pas d'édition d'évaluation expirée le jour J).
2. Un tenant Entra ID **neuf** par participant, avec un compte administrateur global et l'essai P2 activé (les essais demandent parfois une carte bancaire ou un numéro de téléphone : c'est à l'organisme de les ouvrir).
3. Un abonnement Azure par participant (ou un abonnement partagé avec un groupe de ressources par participant).
4. Un téléphone par participant avec **Microsoft Authenticator** (les participants utilisent le leur : le dire dans la convocation). En option : une clé FIDO2 par participant pour le TP sans mot de passe.
5. L'autorisation de sortie HTTPS vers les services Microsoft et GitHub ; Tor autorisé ou non (TP 08 : une alternative est prévue).
6. Une zone DNS que le formateur peut modifier (`<domaine-du-lab>`), pour les enregistrements TXT des domaines personnalisés. Sinon : rester en `onmicrosoft.com`.

## 4. Préparation en une commande par machine

Copier le dossier `lab\` et `donnees\` du dépôt sur chaque VM (ou cloner le dépôt), puis, **en administrateur, dans Windows PowerShell** :

**DC01** (deux passages : le premier crée la forêt et redémarre)

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\lab\preparer-dc01.ps1 -NN 01 -Domaine brumea01.<domaine-du-lab>
```

**SRV01** (deux passages : le premier rejoint le domaine et redémarre ; le second en `BRUMEA\Administrateur`)

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\lab\preparer-srv01.ps1
```

**PC01**

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\lab\preparer-pc01.ps1
```

**Le tenant** (depuis SRV01, dans PowerShell 7) :

```powershell
pwsh -File C:\formation\lab\initialiser-tenant.ps1 -NN 01
```

Chaque script est relançable sans risque et finit par un bilan OK / ÉCHEC.

## 5. Vérifications la veille

Sur SRV01, dans PowerShell 7 :

```powershell
pwsh -File C:\formation\lab\verifier-lab.ps1 -NN 01 -Tenant
```

Résultat attendu : toutes les lignes `OK`, puis `Lab prêt.`

À vérifier aussi à la main :

- `http://srv01.brumea.local:8080` affiche Brumea Dossiers avec le bandeau « mots de passe locaux » ;
- la page des QCM répond : `https://iamatj.github.io/microsoft-entra-id-administration-identites-cloud-hybrides/qcm/` ;
- dans le Centre d'administration Microsoft Entra, **Facturation > Licences** montre Microsoft Entra ID P2.

## 6. Ce que fait chaque script

| Script | Machine | Ce qu'il fait |
|--------|---------|---------------|
| `preparer-dc01.ps1` | DC01 | AD DS, forêt `brumea.local`, OU (`Siege`, `Cabinets/Rennes|Lorient|Vannes`, `Quimper`, `Postes/Lorient|Rennes`, `Groupes`, `Comptes-Service`), 12 comptes de `donnees/annuaire-ad.csv` et `svc-sauvegarde`, groupes `GG-*`, `GPO-Verrouillage-Ecran` (filtrée sur un groupe vide : piège du TP 03), modèles ADMX Edge dans `C:\lab\admx`, doublon de `proxyAddresses` et adresse de `j.martin` (pièges du TP 04) |
| `preparer-srv01.ps1` | SRV01 | jonction au domaine, PowerShell 7, Git, Azure CLI, Python dans `C:\Brumea\python`, modules `Microsoft.Graph` et `Microsoft.Graph.Beta`, RSAT AD et GPMC, dépôt dans `C:\formation`, Brumea Dossiers en tâche planifiée `BrumeaDossiers` (port 8080), TLS 1.2 pour .NET (prérequis d'Entra Connect) |
| `preparer-pc01.ps1` | PC01 | DNS vers DC01, jonction au domaine dans `OU=Rennes,OU=Postes,OU=Brumea` |
| `initialiser-tenant.ps1` | SRV01 (pwsh) | sécurité par défaut désactivée, paramètres utilisateur permissifs, `stagiaire.it` administrateur global permanent, `julien.martin` cloud, un invité |
| `verifier-lab.ps1` | SRV01 (pwsh) | bilan, ne modifie rien |

**Ne pas** réinitialiser le tenant entre deux jours : les TP s'enchaînent (groupes, politiques, applications du jour précédent sont réutilisés).

## 7. Dépannage

| Symptôme | Cause probable | Que faire |
|----------|----------------|-----------|
| `Add-Computer` : domaine introuvable | DNS de la VM ≠ 10.10.0.10 | `Get-DnsClientServerAddress` ; relancer le script, qui règle le DNS |
| Les accents s'affichent mal dans un script | fichier lu en ANSI par Windows PowerShell 5.1 | lancer les scripts depuis le dépôt cloné (fichiers en UTF-8 avec BOM), ou dans `pwsh` |
| `Install-Module` échoue | PowerShell Gallery bloquée, ou TLS 1.0 | `[Net.ServicePointManager]::SecurityProtocol = 'Tls12'` ; vérifier le proxy |
| Brumea Dossiers ne répond pas | tâche arrêtée, dépendance Python manquante | `C:\Brumea\python\python.exe C:\formation\app\app.py` pour voir l'erreur |
| `Connect-MgGraph` boucle ou refuse | consentement administrateur aux autorisations demandées | se connecter avec `admin@…` et cocher « Consentement au nom de votre organisation » |
| Pas de licence P2 | essai non activé | Centre d'administration Microsoft 365 > Facturation > Acheter des services > Microsoft Entra ID P2 (essai) |
| L'assistant Entra Connect refuse le compte | compte avec MFA obligatoire ou rôle insuffisant | utiliser `admin@…onmicrosoft.com` (administrateur global ou administrateur de l'identité hybride) |
