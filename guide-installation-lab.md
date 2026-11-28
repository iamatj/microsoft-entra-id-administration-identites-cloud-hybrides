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
| Licences | **Microsoft Entra ID P2** (25 licences, essai ou payantes) ; Microsoft 365 E5 en plus si le client l'a |
| Abonnement Azure | un abonnement (ou un groupe de ressources avec le rôle Propriétaire) : identités managées, RBAC Azure, Log Analytics |
| Domaine personnalisé | `brumeaNN.<domaine-du-lab>` : le formateur ajoute l'enregistrement TXT dans la zone DNS du lab au TP 01 |

Sans domaine personnalisé, tout fonctionne en `onmicrosoft.com` : le TP 01 le signale, et au TP 04 les UPN prennent le suffixe `brumeaNN.onmicrosoft.com`.

## 3. Qui fournit quoi (à lancer au moins trois semaines avant)

Le lab a deux fournisseurs : **Hexceos** héberge les machines, **le client** crée les tenants. Le formateur ne crée rien lui-même.

### Hexceos : les machines et le réseau

1. Les 3 VM par participant, avec les noms, IP et tailles du § 1, en Windows **sous licence** (pas d'édition d'évaluation expirée le jour J).
2. Un réseau `10.10.0.0/24` isolé par participant, avec sortie HTTPS vers les services Microsoft (`login.microsoftonline.com`, `graph.microsoft.com`, `*.msappproxy.net`, `*.servicebus.windows.net`), la PowerShell Gallery et GitHub.
3. L'accès Bureau à distance des participants à chaque VM, et la liste des adresses et identifiants à remettre le premier matin.
4. Tor autorisé ou non en sortie (TP 08 : une alternative est prévue si non).
5. Un instantané des VM juste après la préparation (§ 4), pour restaurer un participant bloqué sans tout refaire.

### Le client : les tenants

1. Un tenant Entra ID **neuf et dédié à la formation** par participant, jamais un tenant de production : les TP désactivent la sécurité par défaut, créent des administrateurs globaux et des politiques d'accès conditionnel.
2. Le nom `brumeaNN.onmicrosoft.com` si disponible. Sinon, le client communique les noms réels : les participants les reportent dans `$Tenant` en tête de chaque TP, rien d'autre ne change.
3. Un compte `admin@…` **administrateur global** par tenant, sans MFA imposée au départ (le TP 06 la met en place), mot de passe remis au formateur.
4. **Microsoft Entra ID P2** actif sur 25 licences dès la veille (l'essai de 30 jours couvre les 4 jours s'il est ouvert moins de deux semaines avant).
5. Un abonnement Azure rattaché au tenant, ou un groupe de ressources avec le rôle Propriétaire pour `admin@…` (identités managées, RBAC Azure, Log Analytics).
6. En option, une zone DNS où ajouter les enregistrements TXT des domaines personnalisés (`<domaine-du-lab>`). Sinon : rester en `onmicrosoft.com`.

### Les participants

Un téléphone avec **Microsoft Authenticator** (le dire dans la convocation). En option : une clé FIDO2 chacun pour le TP sans mot de passe.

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

Si le client a donné un autre nom de tenant, ajouter `-NomTenant <nom>.onmicrosoft.com` (même chose pour `verifier-lab.ps1`).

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
| Pas de licence P2 | licence non activée par le client | demander au client de l'activer ; en dépannage, Centre d'administration Microsoft 365 > Facturation > Acheter des services > Microsoft Entra ID P2 (essai) |
| L'assistant Entra Connect refuse le compte | compte avec MFA obligatoire ou rôle insuffisant | utiliser `admin@…onmicrosoft.com` (administrateur global ou administrateur de l'identité hybride) |
