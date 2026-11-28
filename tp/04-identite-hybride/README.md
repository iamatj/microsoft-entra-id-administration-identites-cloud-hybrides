# TP 04 – Identité hybride : Entra Connect Sync et Cloud Sync

| Durée | Branche | Correction |
|-------|---------|------------|
| 150 min (jour 2 : 30 min de 12h00 à 12h30, déjeuner, 105 min de 13h30 à 15h15, pause, puis 15 min de 15h30 à 15h45) | `tp-04-identite-hybride` | `solutions/04-identite-hybride/` (`README.md` et `scripts/verifier-avant-synchro.ps1`) |

## L'incident

> Mardi, 11h30. Les salariés de Brumea ont deux mots de passe : celui du poste (l'AD) et celui de Microsoft 365 (le cloud), qui n'expirent pas au même moment. Le support croule. Julien Martin, chef de mission à Rennes, a même deux comptes : celui de l'AD et celui que le prestataire lui a créé dans le cloud. Et Gwenaëlle annonce le rachat du cabinet de Quimper : « Leurs 30 comptes doivent pouvoir se connecter à Microsoft 365 dès le mois prochain, mais leur AD sera fusionné avec le nôtre plus tard. »

## Objectifs

- Préparer l'AD avant de synchroniser : suffixe UPN routable, doublons d'adresses.
- Installer Microsoft Entra Connect Sync en mode personnalisé : synchronisation du hachage de mot de passe (PHS), filtrage par OU.
- Comprendre la correspondance souple (soft match) et la source d'autorité.
- Suivre les cycles de synchronisation, et Connect Health.
- Installer Microsoft Entra Cloud Sync pour une autre OU, et faire cohabiter les deux moteurs.
- Diagnostiquer et corriger une erreur de synchronisation (`AttributeValueMustBeUnique`).

## Point de départ

Sur **SRV01**, dans **PowerShell 7** (les outils RSAT AD sont installés sur SRV01 : tout le TP se fait depuis SRV01, sans aller sur DC01) :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-04-identite-hybride
```

```powershell
$NN      = "01"                           # votre numéro de participant
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"   # le domaine vérifié au TP 01 (ou $Tenant si le lab n'en a pas)
$Brumea  = "OU=Brumea,DC=brumea,DC=local"
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "User.ReadWrite.All", "Group.Read.All", "Organization.Read.All"
```

**Résultat attendu** : le prompt revient sans erreur.

> **Une seule règle, mais vitale.** Un objet AD ne doit être synchronisé que par **un seul** moteur. Ici : Entra Connect Sync pour `Siege`, `Cabinets`, `Groupes`, `Postes` ; Cloud Sync pour `Quimper`. Jamais la même OU dans les deux.

## Étape 1 – Vérifier l'AD avant de synchroniser (12 min)

```powershell
Copy-Item tp\04-identite-hybride\verifier-avant-synchro.ps1 scripts\
notepad scripts\verifier-avant-synchro.ps1
```

Remplacez les deux `throw "TODO : …"` : le contrôle du suffixe de l'UPN, et la détection des adresses en double entre deux comptes. Puis :

```powershell
.\scripts\verifier-avant-synchro.ps1 -Domaine $Domaine
```

**Résultat attendu** : `13 compte(s) contrôlé(s)`, puis 14 problèmes :
- 13 fois `UPN non routable ou non vérifié` : tous les comptes sont en `…@brumea.local` ;
- 1 fois `Adresse en double` : `e.cariou, k.lefloch` partagent `accueil@<domaine>`.

Le script se termine par `ÉCHEC : 14 problème(s)…`.

> Microsoft fournit un outil graphique pour ces contrôles, **IdFix**. Notre script en fait l'essentiel, et il est rejouable à chaque nouvel import de comptes.

**Q1** – Que se passerait-il si on synchronisait les comptes avec leur UPN `@brumea.local` ?

## Étape 2 – Le suffixe UPN routable (8 min)

```powershell
Get-ADForest | Select-Object Name, UPNSuffixes
Set-ADForest -Identity brumea.local -UPNSuffixes @{ Add = $Domaine }
Get-ADForest | Select-Object Name, UPNSuffixes
```

**Résultat attendu** : `UPNSuffixes` vide, puis `{brumeaNN.<domaine-du-lab>}`.

```powershell
Get-ADUser -SearchBase $Brumea -Filter "UserPrincipalName -like '*@brumea.local'" | ForEach-Object {
    Set-ADUser $_ -UserPrincipalName ("{0}@{1}" -f $_.SamAccountName, $Domaine)
}
Get-ADUser -SearchBase $Brumea -Filter * | Select-Object SamAccountName, UserPrincipalName | Format-Table -AutoSize
.\scripts\verifier-avant-synchro.ps1 -Domaine $Domaine
```

**Résultat attendu** : les 13 comptes en `<sam>@brumeaNN.<domaine-du-lab>`. Le script ne signale plus que l'adresse en double. **On la laisse volontairement** : vous verrez à l'étape 12 comment l'erreur se manifeste, et comment la corriger.

**Q2** – Les salariés ouvrent leur session Windows avec `BRUMEA\j.martin`. Changer leur UPN change-t-il quelque chose pour eux ?

## Étape 3 – Préparer la correspondance souple de Julien Martin, et la clé KDS (5 min)

Entra Connect rapprochera le compte AD `j.martin` du compte cloud `julien.martin` s'ils ont la **même adresse SMTP principale** : c'est la **correspondance souple** (soft match). Comparez :

```powershell
Get-ADUser j.martin -Properties mail, proxyAddresses | Select-Object UserPrincipalName, mail, proxyAddresses
$jm = Get-MgUser -UserId "julien.martin@$Tenant" -Property Id, UserPrincipalName, Mail, ProxyAddresses, CreatedDateTime
$jm | Select-Object Id, UserPrincipalName, Mail, ProxyAddresses, CreatedDateTime
```

**Résultat attendu** : dans l'AD, `mail` = `julien.martin@<domaine>` et `proxyAddresses` = `SMTP:julien.martin@<domaine>`. Dans le cloud, `Mail` = `julien.martin@brumeaNN.onmicrosoft.com` (le prestataire l'a créé avant que le domaine existe). **Notez l'`Id` du compte cloud.**

Si les deux adresses diffèrent, la correspondance échouera et Entra Connect créera un **second** Julien Martin. Alignez le compte cloud sur l'adresse de l'AD :

```powershell
Update-MgUser -UserId $jm.Id -Mail "julien.martin@$Domaine"
Get-MgUser -UserId $jm.Id -Property Mail, ProxyAddresses | Select-Object Mail, ProxyAddresses
```

**Résultat attendu** : `Mail` = `julien.martin@brumeaNN.<domaine-du-lab>`, et `ProxyAddresses` contient `SMTP:julien.martin@brumeaNN.<domaine-du-lab>` (quelques secondes peuvent être nécessaires ; relancez la seconde commande). Si les deux adresses étaient déjà identiques (lab sans domaine personnalisé), il n'y a rien à faire.

L'agent Cloud Sync (étape 10) utilisera un **compte de service administré de groupe** (gMSA), qui exige une clé racine KDS dans le domaine :

```powershell
Invoke-Command -ComputerName DC01 -ScriptBlock { Get-KdsRootKey | Select-Object KeyId, EffectiveTime }
```

Si rien ne s'affiche, créez-la (sur un lab à un seul DC, on la rend utilisable immédiatement) :

```powershell
Invoke-Command -ComputerName DC01 -ScriptBlock { Add-KdsRootKey -EffectiveTime ((Get-Date).AddHours(-10)) }
```

**Q3** – Correspondance souple et correspondance stricte (hard match) : quelle différence ? Pourquoi la correspondance souple est-elle un risque, et comment Microsoft le limite-t-il ?

## Étape 4 – Télécharger et lancer Entra Connect (5 min)

Sur SRV01, dans Edge : <https://entra.microsoft.com>, **Identité > Gestion hybride > Microsoft Entra Connect > Connect Sync**, puis le lien **Télécharger Microsoft Entra Connect** (si le lien n'est pas là : page **Vue d'ensemble** de Microsoft Entra Connect). Enregistrez `AzureADConnect.msi` dans **Téléchargements**, puis double-cliquez dessus.

**Résultat attendu** : l'installation des fichiers dure une minute, puis l'assistant s'ouvre sur **Bienvenue dans Microsoft Entra Connect**.

**Laissez l'assistant ouvert sur cette page pendant le déjeuner.** Ne fermez pas la session Bureau à distance (déconnectez-vous seulement, avec la croix de la fenêtre).

## Pause déjeuner (12h30 – 13h30)

## Étape 5 – L'assistant Entra Connect, en mode personnalisé (25 min)

Au retour, sur SRV01 :

1. **Bienvenue** : cochez **J'accepte les termes du contrat de licence et la déclaration de confidentialité**, puis **Continuer**.
2. **Paramètres rapides** : cliquez sur **Personnaliser** (surtout pas **Utiliser les paramètres rapides** : ils synchroniseraient toute la forêt, `Quimper` et `Comptes-Service` compris).
3. **Installer les composants requis** : ne cochez rien, **Installer** (une à deux minutes).
4. **Connexion de l'utilisateur** : **Synchronisation de hachage de mot de passe**. Laissez **Activer l'authentification unique** décoché. **Suivant**.
5. **Se connecter à Microsoft Entra ID** : **Suivant**, puis connectez-vous avec `admin@brumeaNN.onmicrosoft.com` et validez la MFA (sécurité par défaut).
6. **Connecter vos annuaires** : **Type d'annuaire** : Active Directory, **Forêt** : `brumea.local`, **Ajouter un annuaire**. Choisissez **Créer un compte AD**, saisissez `BRUMEA\Administrateur` et `Brumea-Lab-2026!`, **OK**. La forêt apparaît dans **Annuaires configurés**. **Suivant**.
7. **Configuration de la connexion Microsoft Entra** : le tableau montre `brumea.local` **Non ajouté** et `brumeaNN.<domaine-du-lab>` **Vérifié**. **Attribut utilisateur** : `userPrincipalName`. Cochez **Continuer sans faire correspondre tous les suffixes UPN à des domaines vérifiés**, **Suivant**.
8. **Filtrage domaine/unité d'organisation** : choisissez **Synchroniser les domaines et unités d'organisation sélectionnés**, dépliez `brumea.local`, **décochez tout**, puis dépliez `Brumea` et cochez **uniquement** `Cabinets`, `Groupes`, `Postes`, `Siege`. `Quimper` et `Comptes-Service` restent **décochés**. **Suivant**.
9. **Identification de vos utilisateurs** : **Les utilisateurs ne sont représentés qu'une seule fois dans tous les annuaires** ; **Laisser Azure gérer l'ancre source**. **Suivant**.
10. **Filtrer les utilisateurs et les appareils** : **Synchroniser tous les utilisateurs et appareils**. **Suivant**.
11. **Fonctionnalités facultatives** : **Synchronisation du hachage de mot de passe** est coché ; ne cochez rien d'autre (l'écriture différée du mot de passe est en bonus). **Suivant**.
12. **Prêt à configurer** : cochez **Démarrer le processus de synchronisation une fois la configuration terminée** ; laissez **Activer le mode intermédiaire** décoché. **Installer**.

**Résultat attendu** : après 3 à 5 minutes, **Configuration terminée**, avec éventuellement des avertissements (Corbeille AD non activée, conseils d'appareils hybrides : on y vient au TP 05). **Quitter**.

> **Piège – la Corbeille AD.** L'assistant recommande d'activer la Corbeille Active Directory : sans elle, un compte supprimé par erreur dans l'AD est supprimé dans le cloud, et le restaurer dans l'AD crée un nouvel objet. On l'activera au TP 12.

**Q4** – Pourquoi exclure `Comptes-Service` de la synchronisation ? Et pourquoi `Quimper` sera-t-il pris en charge par un autre moteur ?

## Étape 6 – La première synchronisation (15 min)

Ouvrez **Synchronization Service** (menu Démarrer, dossier **Microsoft Entra Connect** ; le programme s'appelle aussi `miisclient.exe`), onglet **Operations**.

**Résultat attendu** : une série de lignes sur les deux connecteurs (`brumea.local` et `brumeaNN.onmicrosoft.com - AAD`) : **Full Import**, **Full Synchronization**, **Export**, avec l'état **success** (ou **completed-export-errors**, voir l'étape 12). Cliquez sur la ligne **Export** du connecteur AAD : en bas, **Adds** et **Updates** comptent les objets envoyés.

Les cmdlets de synchronisation (module `ADSync`) ne fonctionnent que dans **Windows PowerShell 5.1**. Pour rester dans le même terminal, on les appelle à travers `powershell.exe` :

```powershell
function Lancer-ADSync([string] $Commande) {
    powershell.exe -NoProfile -Command "Import-Module 'C:\Program Files\Microsoft Azure AD Sync\Bin\ADSync\ADSync.psd1'; $Commande"
}
Lancer-ADSync "Get-ADSyncScheduler | Format-List SyncCycleEnabled, CurrentlyEffectiveSyncCycleInterval, NextSyncCycleStartTimeInUTC, SyncCycleInProgress, StagingModeEnabled"
```

**Résultat attendu** : `SyncCycleEnabled : True`, `CurrentlyEffectiveSyncCycleInterval : 00:30:00`, `StagingModeEnabled : False`.

Côté cloud :

```powershell
Get-MgOrganization | Select-Object OnPremisesSyncEnabled, OnPremisesLastSyncDateTime
Get-MgUser -All -Filter "onPremisesSyncEnabled eq true" -ConsistencyLevel eventual -CountVariable nbUtilisateurs -Property DisplayName, UserPrincipalName, OnPremisesSamAccountName, Department |
    Format-Table DisplayName, UserPrincipalName, OnPremisesSamAccountName, Department -AutoSize
$nbUtilisateurs
Get-MgGroup -All -Filter "onPremisesSyncEnabled eq true" -ConsistencyLevel eventual -CountVariable nbGroupes | Select-Object DisplayName
```

**Résultat attendu** : `OnPremisesSyncEnabled` = `True` et une date récente ; **10 utilisateurs** synchronisés (les 3 du siège et les 7 des cabinets de Rennes, Lorient et Vannes, pas ceux de Quimper ni `svc-sauvegarde`), en `@brumeaNN.<domaine-du-lab>` ; **5 groupes** `GG-…`.

Dans le portail : **Identité > Utilisateurs > Tous les utilisateurs** : la colonne **Synchronisation locale activée** vaut **Oui** pour ces comptes. Ouvrez `Paul Tanguy` : le bouton **Modifier les propriétés** est grisé pour la plupart des champs.

**Q5** – L'assistant a créé deux comptes de service : un dans l'AD (`MSOL_…`), un dans Entra ID (`Sync_SRV01_…`). À quoi sert chacun, et quels droits ont-ils ?

## Étape 7 – La correspondance souple de Julien Martin (10 min)

```powershell
Get-MgUser -Filter "displayName eq 'Julien Martin'" -Property Id, UserPrincipalName, Mail, OnPremisesSyncEnabled, OnPremisesImmutableId, OnPremisesSamAccountName, CreatedDateTime |
    Select-Object Id, UserPrincipalName, Mail, OnPremisesSyncEnabled, OnPremisesImmutableId, OnPremisesSamAccountName, CreatedDateTime
```

**Résultat attendu** : **un seul** Julien Martin, avec le **même `Id`** que celui noté à l'étape 3, la même date de création (avant la formation), et désormais `OnPremisesSyncEnabled` = `True`, un `OnPremisesImmutableId` (l'ancre source, en base64), `OnPremisesSamAccountName` = `j.martin`. Son UPN est devenu `j.martin@brumeaNN.<domaine-du-lab>`.

> Si vous voyez **deux** Julien Martin : la correspondance a échoué (adresses différentes au moment de la synchronisation). Voir les déblocages de la correction.

**Q6** – Qu'est-il arrivé au mot de passe que le prestataire avait donné au compte cloud ? Et à ses licences, ses groupes cloud, ses fichiers OneDrive s'il en avait ?

## Étape 8 – Les mots de passe et le cycle delta (15 min)

**Le hachage de mot de passe.** Changez le mot de passe de Paul Tanguy dans l'AD :

```powershell
Set-ADAccountPassword p.tanguy -Reset -NewPassword (ConvertTo-SecureString "Saison-Fiscale-2026!" -AsPlainText -Force)
Get-Date
```

Attendez **2 minutes** (la synchronisation des mots de passe tourne toutes les 2 minutes, indépendamment du cycle de 30 minutes). Puis, fenêtre **InPrivate** d'Edge, <https://myaccount.microsoft.com>, connectez-vous avec `p.tanguy@brumeaNN.<domaine-du-lab>` et `Saison-Fiscale-2026!`.

**Résultat attendu** : la connexion réussit avec le mot de passe de l'AD. La sécurité par défaut propose l'inscription à Authenticator : choisissez **Ignorer pour le moment** (si le lien est proposé) ou fermez la fenêtre.

**Un attribut et le cycle delta.** Maëlle Riou est promue :

```powershell
Set-ADUser m.riou -Title "Comptable"
Lancer-ADSync "Start-ADSyncSyncCycle -PolicyType Delta"
```

**Résultat attendu** : `Result : Success` (le cycle est lancé, il dure une à deux minutes).

```powershell
Get-MgUser -UserId "m.riou@$Domaine" -Property JobTitle | Select-Object JobTitle
```

**Résultat attendu** : `Comptable` (relancez après une minute si c'est encore `Assistante comptable`).

Essayez maintenant de modifier ce compte dans le cloud :

```powershell
Update-MgUser -UserId "m.riou@$Domaine" -JobTitle "Directrice"
```

**Résultat attendu** : une erreur `Unable to update the specified properties for on-premises mastered Directory Sync objects…`.

**Q7** – Que transmet exactement la synchronisation du hachage de mot de passe ? Le mot de passe en clair circule-t-il ? Si un compte est désactivé dans l'AD, quand ne peut-il plus se connecter au cloud ?

**Q8** – `-PolicyType Delta` ou `-PolicyType Initial` : quand utiliser chacun ?

## Étape 9 – L'état dans le portail et Connect Health (10 min)

**Identité > Gestion hybride > Microsoft Entra Connect > Connect Sync**. **Résultat attendu** : **État de la synchronisation** : Activé ; **Dernière synchronisation** : il y a moins d'une heure ; **Synchronisation du hachage de mot de passe** : Activé ; **Fédération**, **Authentification unique transparente**, **Authentification directe** : Désactivé.

Cliquez sur **Microsoft Entra Connect Health**, puis **Services de synchronisation**. **Résultat attendu** : votre service de synchronisation, état **Sain**. Ouvrez-le : alertes, **Erreurs de synchronisation**, temps de chaque opération.

> L'agent Connect Health est installé avec Entra Connect. Ses premières données peuvent mettre jusqu'à une heure à arriver : si la liste est vide, revenez-y au TP 05.

**Q9** – Que permet Connect Health que le Synchronization Service Manager de SRV01 ne permet pas ? De quelle licence a-t-il besoin ?

## Étape 10 – L'agent Cloud Sync pour Quimper (20 min)

Le cabinet de Quimper a son propre AD ; dans le lab, on le simule par l'OU `Quimper`, qu'Entra Connect ne synchronise pas. On la confie à **Cloud Sync** : un agent léger dans l'AD, et toute la configuration dans le cloud.

**Télécharger l'agent.** **Identité > Gestion hybride > Microsoft Entra Connect > Cloud Sync > Agents**, **Télécharger l'agent local**, puis **Accepter les conditions et télécharger**. Lancez `AADConnectProvisioningAgentSetup.exe` depuis **Téléchargements**.

**Installer et configurer** (assistant **Microsoft Entra Provisioning Agent**) :

1. Cochez **J'accepte les termes et conditions de licence**, **Installer**.
2. **Sélectionner l'extension** : **Synchronisation cloud de Microsoft Entra Connect** (pas le provisionnement RH). **Suivant**.
3. **Se connecter à Microsoft Entra ID** : `admin@brumeaNN.onmicrosoft.com`, MFA.
4. **Configurer le compte de service** : **Créer un gMSA**, avec `BRUMEA\Administrateur` et son mot de passe. **Suivant**.
5. **Connecter Active Directory** : **Ajouter un annuaire**, `brumea.local`, `BRUMEA\Administrateur`. **Suivant**.
6. **Configuration de l'agent** : **Confirmer**. **Résultat attendu** : **Configuration de l'agent réussie**. **Quitter**.

```powershell
Get-Service AADConnectProvisioningAgent | Select-Object Name, Status, StartType
Get-ADServiceAccount -Filter * | Select-Object Name, DistinguishedName
```

**Résultat attendu** : le service `Running` ; un gMSA `provAgentgMSA`.

Dans le portail, **Cloud Sync > Agents** (actualisez) : `SRV01.brumea.local`, état **actif**.

**Q10** – Pourquoi l'agent utilise-t-il un gMSA plutôt qu'un compte de service classique ? Dans le lab, l'agent Cloud Sync et Entra Connect sont sur le même serveur : qu'en serait-il en production ?

## Étape 11 – La configuration Cloud Sync de Quimper (10 min)

**Cloud Sync > Configurations > + Nouvelle configuration > Synchronisation AD vers Microsoft Entra ID**. **Domaine** : `brumea.local` ; laissez **Activer la synchronisation de hachage de mot de passe** coché ; **Créer**.

La configuration s'ouvre, à l'état **Désactivé**. Réglez :

1. **Étendue des utilisateurs** (filtres d'étendue) : **Unités d'organisation sélectionnées**, ajoutez `OU=Quimper,OU=Brumea,DC=brumea,DC=local`, **Ajouter**, puis **Enregistrer**.
2. **Propriétés** > **Notification par e-mail** : votre adresse ou `admin@brumeaNN.onmicrosoft.com`. **Empêcher les suppressions accidentelles** : coché, seuil 500. **Enregistrer**.
3. **Vue d'ensemble** : **Vérifier et activer**, relisez l'étendue (**Quimper** seule !), puis **Activer la configuration**.

**Résultat attendu** : la configuration passe à **Sain** ou **En cours**. Le premier cycle démarre dans les 2 minutes : il tournera pendant la pause.

> **Piège – la même OU dans les deux moteurs.** Si l'étendue de Cloud Sync contenait `Cabinets` ou `Siege`, déjà synchronisées par Entra Connect, les deux moteurs se disputeraient les mêmes objets : attributs écrasés en boucle, erreurs, voire suppressions. Vérifiez deux fois l'étendue avant d'activer.

## Pause (15h15 – 15h30)

## Étape 12 – Vérifier Quimper et corriger le doublon (15 min)

```powershell
foreach ($u in "n.kerbrat", "e.cariou") {
    Get-MgUser -UserId "$u@$Domaine" -Property DisplayName, UserPrincipalName, OnPremisesSyncEnabled, ProxyAddresses, OnPremisesProvisioningErrors |
        Select-Object DisplayName, OnPremisesSyncEnabled, @{ n = "Adresses"; e = { $_.ProxyAddresses -join ", " } }, @{ n = "Erreurs"; e = { ($_.OnPremisesProvisioningErrors | ForEach-Object { "$($_.PropertyCausingError) $($_.Value) ($($_.Category))" }) -join "; " } }
}
```

**Résultat attendu** : Nolwenn Kerbrat est synchronisée, sans erreur. Erwan Cariou est synchronisé, mais `accueil@…` **manque** dans ses adresses, et `Erreurs` signale un conflit sur `ProxyAddresses` (`PropertyConflict`) : l'adresse appartient déjà à Kévin Le Floch, arrivé plus tôt par Entra Connect. Entra ID a mis l'adresse en double « en quarantaine » au lieu de bloquer le compte.

Regardez aussi le détail côté Cloud Sync : **Cloud Sync > Configurations > brumea.local > Approvisionner à la demande**. Collez le nom unique d'Erwan Cariou :

```powershell
(Get-ADUser e.cariou).DistinguishedName
```

**Approvisionner**. **Résultat attendu** : les étapes **Importer l'utilisateur**, **Déterminer si l'utilisateur est dans l'étendue**, **Faire correspondre l'utilisateur**, **Effectuer l'action** ; la dernière détaille les attributs exportés ou l'erreur. Les mêmes informations sont dans **Journaux d'approvisionnement**.

**Corriger** : l'adresse générique `accueil@` n'a rien à faire sur deux comptes personnels. Brumea décide de la laisser à Kévin Le Floch (Lorient) et de la retirer à Erwan Cariou, dans l'AD, qui fait foi :

```powershell
$adresse = (Get-ADUser e.cariou -Properties proxyAddresses).proxyAddresses | Where-Object { $_ -like "smtp:accueil@*" }
$adresse
Set-ADUser e.cariou -Remove @{ proxyAddresses = $adresse }
.\scripts\verifier-avant-synchro.ps1 -Domaine $Domaine
```

**Résultat attendu** : `smtp:accueil@…`, puis `OK : aucun problème détecté.`

Relancez **Approvisionner à la demande** pour Erwan Cariou (ou attendez le cycle suivant, 2 minutes), puis relancez la boucle `foreach` du début de l'étape. **Résultat attendu** : `Erreurs` vide pour les deux comptes.

**Q11** – Pourquoi l'erreur est-elle tombée sur Erwan Cariou et pas sur Kévin Le Floch ? Pourquoi un conflit entre deux moteurs différents est-il quand même détecté ?

## Questions de fin

**Q12** – PHS, authentification directe (PTA) ou fédération (ADFS) : expliquez chacune en une phrase, et ce que vous recommandez à Brumea. Que se passe-t-il pour les connexions cloud si SRV01 tombe en panne, dans chacun des trois cas ?

**Q13** – Cloud Sync est plus simple à installer et se configure dans le cloud. Pourquoi Brumea garde-t-elle Entra Connect Sync pour son AD principal ? (Pensez au TP 05.)

**Q14** – Entra Connect fait-il une sauvegarde de l'AD ? Si Yannick supprime par erreur l'OU `Cabinets` (protection désactivée), que se passe-t-il dans le cloud, et qu'est-ce qui limite les dégâts ?

## Fin du TP

Ne désinstallez rien : Entra Connect Sync et l'agent Cloud Sync restent sur SRV01 pour toute la formation. Les 12 comptes AD sont dans le cloud (10 par Entra Connect, 2 par Cloud Sync), avec leurs UPN sur `$Domaine`. Gardez en tête le mot de passe de Paul Tanguy (`Saison-Fiscale-2026!`) : il resservira.

## Bonus

- **Écriture différée du mot de passe** : relancez l'assistant Entra Connect (**Configurer > Personnaliser les options de synchronisation**), cochez **Écriture différée du mot de passe** dans **Fonctionnalités facultatives**. Puis **Protection > Réinitialisation du mot de passe > Intégration locale** : l'option est disponible. Ajoutez `j.martin` à `SG-SSPR-Pilote` et testez <https://aka.ms/sspr> pour lui.
- **Authentification directe (PTA)** : dans l'assistant, page **Connexion de l'utilisateur**, notez ce qu'il faudrait installer (agents PTA, au moins trois en production). Ne l'activez pas.
- Dans **Synchronization Service**, onglet **Metaverse Search**, cherchez `j.martin` et ouvrez ses **Connectors** : un objet dans le connecteur AD, un dans le connecteur AAD.
- `Lancer-ADSync "Get-ADSyncConnectorRunStatus"` pendant un cycle.
