# TP 05 – Appareils : jonction hybride et gestion

| Durée | Branche | Correction |
|-------|---------|------------|
| 45 min (jour 2, 16h00 – 16h45) | `tp-05-appareils` | `solutions/05-appareils/` (`README.md` et `scripts/appareils-inactifs.ps1`) |

## L'incident

> Mardi, 15h45. Gwenaëlle Le Bihan appelle depuis la gare Montparnasse : elle a oublié son portable professionnel dans le train Rennes – Paris. Inès pose trois questions : était-il chiffré ? peut-on l'empêcher d'accéder aux données de Brumea ? et combien d'autres appareils « fantômes » traînent dans l'annuaire ? Yannick ne sait répondre à aucune : les postes sont dans l'AD, mais Entra ID ne les connaît pas.

## Objectifs

- Configurer la jonction hybride dans Entra Connect (point de connexion de service, SCP).
- Joindre PC01 en hybride et lire `dsregcmd /status`.
- Distinguer appareil inscrit, joint et joint hybride dans le portail.
- Désactiver un appareil perdu, et savoir ce que cela protège (et ce que cela ne protège pas).
- Régler qui peut joindre des appareils et qui est administrateur local.
- Écrire `scripts/appareils-inactifs.ps1`.

## Point de départ

Sur **SRV01**, dans **PowerShell 7** :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-05-appareils
```

```powershell
$NN      = "01"                           # votre numéro de participant
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"   # le domaine vérifié au TP 01 (ou $Tenant)
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "Device.Read.All", "Directory.AccessAsUser.All"
function Lancer-ADSync([string] $Commande) {
    powershell.exe -NoProfile -Command "Import-Module 'C:\Program Files\Microsoft Azure AD Sync\Bin\ADSync\ADSync.psd1'; $Commande"
}
Get-ADComputer PC01 | Select-Object DistinguishedName
```

**Résultat attendu** : `CN=PC01,OU=Lorient,OU=Postes,OU=Brumea,DC=brumea,DC=local` (déplacé au TP 03). `OU=Postes` est dans l'étendue d'Entra Connect (TP 04) : c'est indispensable pour la jonction hybride.

> **Piège – `Directory.AccessAsUser.All`.** Ce scope permet à Graph PowerShell d'agir avec **tous** les droits du compte connecté. Il est nécessaire ici pour créer et désactiver un appareil, mais on ne le demande jamais par habitude.

## Étape 1 – Configurer la jonction hybride dans Entra Connect (8 min)

Sur SRV01, lancez **Microsoft Entra Connect** (icône sur le bureau, ou menu Démarrer, dossier **Microsoft Entra Connect**, programme **Microsoft Entra Connect Sync**), puis **Configurer**.

1. **Tâches supplémentaires** : **Configurer les options d'appareil**, **Suivant**. Page **Vue d'ensemble** : **Suivant**.
2. **Se connecter à Microsoft Entra ID** : `admin@brumeaNN.onmicrosoft.com`, MFA.
3. **Options d'appareil** : **Configurer la jonction Microsoft Entra hybride**, **Suivant**.
4. **Systèmes d'exploitation des appareils** : **Appareils Windows 10 ou version ultérieure joints au domaine**, **Suivant**.
5. **Configuration du SCP** : cochez la forêt `brumea.local`, **Service d'authentification** : **Microsoft Entra ID**, puis **Ajouter** : `BRUMEA\Administrateur` et son mot de passe (il faut un administrateur de l'entreprise pour écrire dans la partition de configuration). **Suivant**.
6. **Prêt à configurer** : **Configurer**. **Résultat attendu** : **Configuration terminée**. **Quitter**.

Vérifiez le SCP :

```powershell
$conf = (Get-ADRootDSE).configurationNamingContext
Get-ADObject -Identity "CN=62a0ff2e-97b9-4513-943f-0d221bd30080,CN=Device Registration Configuration,CN=Services,$conf" -Properties keywords |
    Select-Object -ExpandProperty keywords
(Get-MgOrganization).Id
```

**Résultat attendu** : deux lignes, `azureADName:<un domaine de votre tenant>` et `azureADId:<GUID>` ; le GUID est votre ID de locataire (dernière commande).

**Q1** – À quoi sert ce SCP ? Pourquoi est-il dans la partition de **configuration** de la forêt, et pas dans le domaine ?

## Étape 2 – Joindre PC01 (12 min)

Ouvrez une session Bureau à distance sur **PC01** (`10.10.0.30`) avec `BRUMEA\Administrateur`. Ouvrez une **invite de commandes en administrateur**.

```
dsregcmd /status | findstr /i "AzureAdJoined EnterpriseJoined DomainJoined DomainName"
```

**Résultat attendu** : `AzureAdJoined : NO`, `EnterpriseJoined : NO`, `DomainJoined : YES`, `DomainName : BRUMEA`.

Déclenchez l'inscription sans attendre la prochaine ouverture de session :

```
schtasks /run /tn "\Microsoft\Windows\Workplace Join\Automatic-Device-Join"
```

**Résultat attendu** : `Opération réussie : tentative d'exécution de la tâche planifiée…`. Le poste lit le SCP, crée un certificat et l'écrit dans **son** objet ordinateur de l'AD (attribut `userCertificate`).

Revenez sur **SRV01** (PowerShell 7) :

```powershell
Get-ADComputer PC01 -Properties userCertificate | Select-Object Name, @{ n = "Certificats"; e = { $_.userCertificate.Count } }
Lancer-ADSync "Start-ADSyncSyncCycle -PolicyType Delta"
```

**Résultat attendu** : `Certificats` = 1 ou plus (sinon, attendez 30 secondes et relancez la première commande), puis `Result : Success`. Après une à deux minutes :

```powershell
Get-MgDevice -Filter "displayName eq 'PC01'" -Property DisplayName, TrustType, AccountEnabled, RegistrationDateTime, OnPremisesSyncEnabled |
    Select-Object DisplayName, TrustType, AccountEnabled, RegistrationDateTime, OnPremisesSyncEnabled
```

**Résultat attendu** : `PC01`, `TrustType` = `ServerAd`, `OnPremisesSyncEnabled` = `True`, `RegistrationDateTime` **vide** : l'appareil est connu d'Entra ID (par la synchronisation), mais pas encore inscrit. Dans le portail, il apparaît **En attente**.

Retournez sur **PC01** et relancez la tâche, puis vérifiez :

```
schtasks /run /tn "\Microsoft\Windows\Workplace Join\Automatic-Device-Join"
dsregcmd /status
```

**Résultat attendu** (au bout de quelques secondes ; relancez `dsregcmd /status` si besoin) : section **Device State** : `AzureAdJoined : YES`, `DomainJoined : YES` ; section **Device Details** : un `DeviceId`, `DeviceAuthStatus : SUCCESS` ; section **Tenant Details** : `TenantName` et `TenantId` de votre tenant. Dans la section **SSO State**, `AzureAdPrt : NO` : normal, `BRUMEA\Administrateur` n'est pas synchronisé.

> **Piège – « En attente » qui dure.** Un appareil joint hybride ne termine son inscription que si les deux moitiés se rejoignent : le poste (certificat écrit dans l'AD) **et** la synchronisation (objet envoyé par Entra Connect). En production, il faut attendre le cycle de 30 minutes et souvent un **redémarrage** ou une nouvelle ouverture de session du poste. On l'a accéléré ici avec la tâche planifiée et un cycle delta.

Fermez la session PC01 (**Déconnexion**).

**Q2** – Pourquoi un poste joint hybride a-t-il besoin d'Entra Connect, alors qu'un poste joint à Entra ID (seulement) n'en a pas besoin ? Pourquoi `LOR-PC01`, `LOR-PC02` et `LOR-PC03`, dans la même OU, n'apparaissent-ils pas dans Entra ID ?

## Étape 3 – Les appareils dans le portail (6 min)

<https://entra.microsoft.com>, **Identité > Appareils > Tous les appareils**. Cliquez sur `PC01`.

**Résultat attendu** : **Type de jointure** : **Joint hybride à Microsoft Entra** ; **Système d'exploitation** : Windows, avec la version ; **Activé** : Oui ; **Inscrit** : la date du jour ; **Gestion des appareils mobiles (MDM)** : Aucun ; **Conforme** : N/A ; **Propriétaire** : aucun. En bas, **Clés de récupération BitLocker** : aucune (PC01 n'est pas chiffré).

```powershell
Get-MgDevice -All -Property DisplayName, TrustType, OperatingSystem, OperatingSystemVersion, ApproximateLastSignInDateTime |
    Format-Table DisplayName, TrustType, OperatingSystem, OperatingSystemVersion, ApproximateLastSignInDateTime -AutoSize
```

**Résultat attendu** : PC01, `ServerAd`, Windows, `10.0.2…`, une date de connexion récente.

**Q3** – `TrustType` peut valoir `Workplace`, `AzureAd` ou `ServerAd`. À quel type de jonction correspond chacun ? Lequel choisir chez Brumea pour : les postes fixes des cabinets, les nouveaux portables des associés, le téléphone personnel d'un comptable qui lit ses courriels ?

## Étape 4 – Le portable perdu (6 min)

Le portable de Gwenaëlle était inscrit dans Entra ID. Simulons-le :

```powershell
$portable = New-MgDevice -AccountEnabled -DisplayName "PC-PORTABLE-GLEBIHAN" -DeviceId ([guid]::NewGuid().Guid) `
    -OperatingSystem "Windows" -OperatingSystemVersion "10.0.26100.1000" `
    -AlternativeSecurityIds @(@{ Type = 99; Key = [System.Text.Encoding]::ASCII.GetBytes("portable-perdu-tp05") })
$portable | Select-Object DisplayName, Id, AccountEnabled
```

**Résultat attendu** : `PC-PORTABLE-GLEBIHAN`, un `Id`, `AccountEnabled` = `True`.

Dans le portail, **Tous les appareils** (actualisez), cochez `PC-PORTABLE-GLEBIHAN`, puis **Désactiver**, et confirmez **Oui**.

```powershell
Get-MgDevice -DeviceId $portable.Id -Property DisplayName, AccountEnabled | Select-Object DisplayName, AccountEnabled
```

**Résultat attendu** : `AccountEnabled` = `False`.

Essayez la même chose sur PC01 :

```powershell
$pc01 = Get-MgDevice -Filter "displayName eq 'PC01'"
Update-MgDevice -DeviceId $pc01.Id -AccountEnabled:$false
```

**Résultat attendu** : une erreur (`Unable to update the specified properties for on-premises mastered Directory Sync objects…`, ou `Insufficient privileges`). PC01 vient de l'AD : c'est là qu'on le désactive.

**Q4** – Désactiver ou supprimer l'appareil perdu : quelle différence ? Qu'est-ce que la désactivation empêche vraiment, et qu'est-ce qu'elle n'empêche pas ? Que faudrait-il en plus pour répondre aux trois questions d'Inès ?

## Étape 5 – Les paramètres d'appareil (5 min)

**Identité > Appareils > Vue d'ensemble > Paramètres de l'appareil**. Réglez :

| Paramètre | Valeur |
|-----------|--------|
| Les utilisateurs peuvent joindre des appareils à Microsoft Entra | **Sélectionné** : `GG-Informatique` |
| Exiger l'authentification multifacteur pour inscrire ou joindre des appareils | **Non** (on le fera par l'accès conditionnel au TP 07) |
| Nombre maximal d'appareils par utilisateur | **10** |
| Inscription des utilisateurs en tant qu'administrateurs locaux sur les appareils joints à Microsoft Entra | **Aucun** |
| Activer Microsoft Entra Local Administrator Password Solution (LAPS) | **Oui** |
| Empêcher les utilisateurs non administrateurs de récupérer les clés BitLocker de leurs appareils | **Oui** |

**Enregistrer**. Cliquez ensuite sur **Gérer les administrateurs locaux supplémentaires sur tous les appareils joints à Microsoft Entra** : c'est le rôle **Administrateur local de l'appareil joint à Microsoft Entra**. Ne l'attribuez pas.

**Q5** – Le réglage « Les utilisateurs peuvent joindre des appareils » limite-t-il la jonction hybride de PC01 ? Pourquoi refuser que l'utilisateur qui joint un appareil en devienne administrateur local ?

## Étape 6 – Le script appareils-inactifs.ps1 (8 min)

```powershell
Copy-Item tp\05-appareils\appareils-inactifs.ps1 scripts\
notepad scripts\appareils-inactifs.ps1
```

Remplacez les `throw "TODO : …"`, puis :

```powershell
.\scripts\appareils-inactifs.ps1
.\scripts\appareils-inactifs.ps1 -Jours 0 -Desactiver -WhatIf
```

**Résultat attendu** :
- premier appel : `2 appareil(s) au total, 1 sans connexion depuis 90 jours`, et la ligne `PC-PORTABLE-GLEBIHAN`, `inscrit` ou `inconnu`, `Active` = `False`, `DerniereConnexion` = `jamais` ;
- second appel (tout appareil est « inactif » avec 0 jour) : les deux appareils listés ; pour PC01, le message `joint hybride, synchronisé depuis l'AD : désactivez l'objet ordinateur dans l'AD` ; `PC-PORTABLE-GLEBIHAN` est déjà désactivé, rien à faire. Aucun changement n'est fait (`-WhatIf`).

**Q6** – Pourquoi Microsoft parle-t-il de date de connexion **approximative** ? Quel seuil d'inactivité proposez-vous à Brumea avant de désactiver, puis avant de supprimer ?

## Questions de fin

**Q7** – Qu'apporterait **Intune** dans l'histoire du portable perdu ? Citez trois actions possibles et le lien avec l'accès conditionnel du TP 07 (politique `CA005-Appareil-Conforme-ou-Joint-Hybride-Paie`).

**Q8** – Qu'est-ce que le **jeton d'actualisation principal** (PRT) d'un poste joint ou joint hybride ? Qu'apporte-t-il à un salarié qui ouvre sa session Windows à Lorient puis Outlook et Brumea Dossiers ?

## Fin du TP

Ne supprimez rien : PC01 reste joint hybride (il servira à l'accès conditionnel et à Entra ID Protection), `PC-PORTABLE-GLEBIHAN` reste désactivé (il illustre les appareils inactifs). Fermez les sessions sur PC01. Gardez les paramètres d'appareil.

## Bonus

- **Un vrai appareil inscrit** : si le formateur fournit une seconde VM Windows 11 (non jointe au domaine), **Paramètres > Comptes > Accès Professionnel ou Scolaire > Connecter**, avec le compte de Léa Corre (`l.corre@…`). Elle apparaît en `Workplace` (**Inscrit à Microsoft Entra**), avec Léa pour propriétaire. Ne le faites pas avec votre ordinateur personnel.
- **Le PRT d'un vrai salarié** : sur PC01, ajoutez Maëlle Riou au groupe local Utilisateurs du Bureau à distance (`Add-LocalGroupMember -SID S-1-5-32-555 -Member BRUMEA\m.riou` dans PowerShell administrateur), ouvrez une session RDP en `BRUMEA\m.riou` (`Brumea-Lab-2026!`), puis `dsregcmd /status` : `AzureAdPrt : YES`. Ouvrez Edge sur <https://myaccount.microsoft.com> : aucune demande de mot de passe.
- `Get-MgDevice -Filter "trustType eq 'ServerAd'" -CountVariable n -ConsistencyLevel eventual` : le compte des appareils joints hybrides.
