# TP 08 – Microsoft Entra ID Protection

| Durée | Branche | Correction |
|-------|---------|------------|
| 45 min : 30 min (14h45 – 15h15), pause, puis 15 min (15h30 – 15h45) | `tp-08-id-protection` | `solutions/08-id-protection/` (`README.md` et `scripts/`) |

La pause coupe le TP après l'étape 4. Les détections de risque mettent de quelques minutes à plusieurs heures à remonter : la pause leur laisse le temps d'apparaître.

## L'incident

> Mercredi, 9h05. Un courriel de l'assureur cyber à Inès Haddad : « Les identifiants de Léa Corre, assistante comptable chez vous, figurent dans une fuite publiée hier sur un forum. » Léa est arrivée lundi, avec la saison fiscale. Le même matin, le journal de connexion montre une tentative sur son compte depuis une adresse IP du réseau Tor. Inès veut savoir ce qu'Entra ID a vu tout seul, et que la prochaine fois, le compte se protège sans attendre qu'elle lise ses courriels.

## Objectifs

- Lire les rapports d'Entra ID Protection : utilisateurs à risque, connexions à risque, détections.
- Distinguer le **risque de connexion** (cette connexion est-elle suspecte ?) du **risque utilisateur** (ce compte est-il compromis ?).
- Provoquer une détection (adresse IP anonyme) et un risque utilisateur élevé (compromission confirmée).
- Écrire deux stratégies d'accès conditionnel basées sur le risque, en Rapport uniquement.
- Remédier, exporter, et voir où conserver les journaux au-delà de 30 jours (Log Analytics).

## Point de départ

Sur SRV01, dans PowerShell 7 (`pwsh`) :

```powershell
cd C:\formation
git fetch
git stash -u
git checkout tp-08-id-protection
$NN      = "01"
$Tenant  = "brumea$NN.onmicrosoft.com"
$Domaine = "brumea$NN.<domaine-du-lab>"
Connect-MgGraph -TenantId $Tenant -NoWelcome -Scopes "User.Read.All", "IdentityRiskyUser.ReadWrite.All", `
    "IdentityRiskEvent.Read.All", "UserAuthenticationMethod.ReadWrite.All", "Policy.Read.All", "AuditLog.Read.All"
Get-MgSubscribedSku | Select-Object SkuPartNumber, ConsumedUnits
```

**Résultat attendu** : une ligne `AAD_PREMIUM_P2` (ou `SPE_E5` / `ENTERPRISEPREMIUM`, qui la contiennent).

> **Licence P2 obligatoire.** Sans P2 (essai compris), les rapports n'affichent que des informations limitées et les conditions **Risque de connexion** / **Risque utilisateur** de l'accès conditionnel sont grisées. Si la commande ne montre pas de P2 : **Facturation** > **Licences** > **Tous les produits** > **+ Essayer/Acheter** > **Microsoft Entra ID P2** > **Essai gratuit**, puis attendez quelques minutes que le groupe `LIC-Entra-P2` du TP 02 attribue les licences.

`scripts/` contient les scripts des TP précédents, dont `exporter-politiques-ac.ps1` (TP 07). `tp/08-id-protection/utilisateurs-a-risque.ps1` est le squelette de l'étape 5.

Les deux recrues de ce TP (fichier `donnees/recrues-saison.csv`, créées au TP 02) :

```powershell
$Lea  = Get-MgUser -Filter "displayName eq 'Léa Corre'"
$Hugo = Get-MgUser -Filter "displayName eq 'Hugo Le Gall'"
$Lea, $Hugo | Select-Object DisplayName, UserPrincipalName, Id
```

**Résultat attendu** : deux comptes en `@brumeaNN.<domaine-du-lab>`. Si une ligne manque, la recrue n'a pas été créée au TP 02 : relancez `scripts/creer-recrues.ps1` (corrigé) avant de continuer.

## Étapes

### Étape 1 – Le tableau de bord (5 min)

**Protection** > **Identity Protection** > **Tableau de bord**. Repérez les trois rapports du menu de gauche : **Utilisateurs à risque**, **Connexions à risque**, **Détections de risque**, et la rubrique **Protéger** (où se trouvaient les anciennes stratégies de risque).

Ouvrez **Détections de risque**. Si le tenant est récent, la liste est vide ; sinon, regardez les colonnes **Type de détection** et **Calendrier de détection** (temps réel ou hors connexion).

**Q1** – Quelle différence entre une détection **en temps réel** et une détection **hors connexion** ? Laquelle peut servir à bloquer la connexion en cours ?

### Étape 2 – Une connexion depuis Tor (8 min)

Hugo se connectera depuis le navigateur Tor. Pour ne pas lui inscrire de MFA, créez-lui un **Passe d'accès temporaire** (TAP, TP 06) d'une heure, utilisable plusieurs fois :

```powershell
$tap = New-MgUserAuthenticationTemporaryAccessPassMethod -UserId $Hugo.Id -BodyParameter @{ lifetimeInMinutes = 60; isUsableOnce = $false }
"$($Hugo.UserPrincipalName)  TAP : $($tap.TemporaryAccessPass)"
```

**Résultat attendu** : l'UPN de Hugo et un code de 8 caractères ou plus.

> Si la commande répond que la méthode n'est pas activée pour l'utilisateur, la stratégie TAP du TP 06 ne vise qu'un groupe : **Protection** > **Méthodes d'authentification** > **Stratégies** > **Passe d'accès temporaire** > **Activer et cibler** : **Tous les utilisateurs** > **Enregistrer**, puis relancez.

Sur **PC01** :

1. Dans Edge, ouvrez <https://www.torproject.org/download/>, téléchargez **Tor Browser pour Windows**, installez-le (dossier proposé, sur le bureau), lancez-le, cliquez sur **Se connecter**.
2. Dans Tor Browser, ouvrez <https://myapps.microsoft.com>, saisissez l'UPN de Hugo, puis le TAP.
3. Deux issues possibles, toutes deux valables pour le TP : la connexion aboutit (sortie Tor dans un pays de `Pays-autorises`), ou elle est **bloquée par `CA003`** (« Vous ne pouvez pas accéder à cette ressource », sortie hors des pays autorisés).
4. Fermez Tor Browser.

> **Si Tor est interdit sur le réseau** (téléchargement filtré, ou connexion qui n'aboutit jamais) : ne cherchez pas à contourner le filtrage. Passez à l'étape 3 ; le formateur montre une détection « Adresse IP anonyme » sur son tenant, et vous testerez le risque de connexion avec **What If** à l'étape 6.

La détection « Adresse IP anonyme » est calculée en temps réel, mais n'apparaît dans les rapports qu'après 5 à 15 minutes, parfois plus. Vous la regarderez après la pause.

**Q2** – Si `CA003` a bloqué la connexion, pourquoi Entra ID a-t-il quand même pu calculer un risque ? Quel niveau de risque de connexion attendez-vous ?

### Étape 3 – Léa : compromission confirmée (8 min)

La fuite signalée par l'assureur n'a pas encore été vue par Microsoft (la détection **Informations d'identification divulguées** est hors connexion, elle peut prendre plusieurs jours). Inès n'attend pas : elle déclare le compte compromis. C'est aussi le moyen de créer un risque utilisateur **immédiatement**, quand on veut tester une stratégie.

```powershell
Confirm-MgRiskyUserCompromised -UserIds @($Lea.Id)
Start-Sleep -Seconds 30
Get-MgRiskyUser -RiskyUserId $Lea.Id | Select-Object UserPrincipalName, RiskLevel, RiskState, RiskDetail, RiskLastUpdatedDateTime
```

**Résultat attendu** : `RiskLevel` = `high`, `RiskState` = `confirmedCompromised`, `RiskDetail` = `adminConfirmedUserCompromised`.

> Si `Get-MgRiskyUser` répond `404 Not Found`, le risque n'est pas encore enregistré : attendez une minute et relancez la seconde commande.

Dans le portail : **Identity Protection** > **Utilisateurs à risque**. Léa y figure, **Niveau de risque** : **Élevé**, **État du risque** : **Compromission confirmée**. Cliquez sur sa ligne : le volet montre **Historique des risques** et les actions possibles (**Réinitialiser le mot de passe**, **Confirmer la compromission de l'utilisateur**, **Ignorer le risque de l'utilisateur**, **Bloquer l'utilisateur**). N'en lancez aucune pour l'instant.

**Q3** – Pourquoi faire l'exercice sur une recrue créée dans le cloud plutôt que sur Maëlle Riou, assistante synchronisée depuis l'AD ? Quelle détection aurait vu la fuite toute seule, et à quelle condition (pensez au TP 04) ?

### Étape 4 – Deux stratégies basées sur le risque (9 min)

Les anciennes **stratégies de risque utilisateur et de connexion** d'Identity Protection sont en cours de retrait : Microsoft demande de passer par l'accès conditionnel, plus souple (exclusions, combinaison avec d'autres conditions, rapport uniquement).

**`CA006-Risque-Connexion-Moyen-MFA`** – **Protection** > **Accès conditionnel** > **Stratégies** > **+ Nouvelle stratégie** :

1. **Utilisateurs** : **Inclure** **Tous les utilisateurs** ; **Exclure** `Compte de secours 01`, `Compte de secours 02` et le rôle **Comptes de synchronisation d'annuaire** (comme au TP 07).
2. **Ressources cibles** : **Toutes les ressources**.
3. **Conditions** > **Risque de connexion** > **Configurer** : **Oui** > cochez **Élevé** et **Moyen** > **Terminé**.
4. **Accorder** > **Exiger l'authentification multifacteur**.
5. **Session** > **Fréquence de connexion** > **Chaque fois**.
6. **Rapport uniquement** > **Créer**.

**`CA007-Risque-Utilisateur-Eleve-Mot-De-Passe`** :

1. **Utilisateurs** et **Ressources cibles** : comme `CA006`.
2. **Conditions** > **Risque utilisateur** > **Configurer** : **Oui** > **Élevé**.
3. **Accorder** > cochez **Exiger la modification du mot de passe** (le portail coche aussi **Exiger l'authentification multifacteur** et impose **Exiger tous les contrôles sélectionnés**).
4. **Session** > **Fréquence de connexion** > **Chaque fois**.
5. **Rapport uniquement** > **Créer**.

> Selon la version du portail, un contrôle plus récent, **Exiger la correction du risque**, peut être proposé à la place de **Exiger la modification du mot de passe** : il choisit lui-même la remédiation adaptée. Gardez **Exiger la modification du mot de passe** pour ce TP.

**Q4** – Pourquoi **Fréquence de connexion : Chaque fois** ? Que se passera-t-il, une fois `CA007` activée, pour un salarié **synchronisé** à risque élevé si l'écriture différée des mots de passe n'est pas configurée ?

> **15h15, pause.** Au retour, reconnectez Graph si besoin (commande du point de départ, puis les lignes `$Lea` et `$Hugo`).

### Étape 5 – Le script `utilisateurs-a-risque.ps1` (8 min)

```powershell
Copy-Item tp\08-id-protection\utilisateurs-a-risque.ps1 scripts\
notepad scripts\utilisateurs-a-risque.ps1
```

Complétez les deux `TODO` :

| TODO | À écrire |
|------|----------|
| 1 | Garder les utilisateurs de `Get-MgRiskyUser -All` dont `RiskState` est `atRisk` ou `confirmedCompromised` |
| 2 | Pour chacun, lire ses détections : `Get-MgRiskDetection -All -Filter "userId eq '<id>'"`, triées de la plus récente à la plus ancienne |

```powershell
.\scripts\utilisateurs-a-risque.ps1
.\scripts\utilisateurs-a-risque.ps1 -Csv $HOME\risques.csv
```

**Résultat attendu** : un tableau avec au moins Léa (`high`, `confirmedCompromised`, détection `adminConfirmedUserCompromised`) et, si Tor a fonctionné et que la détection est remontée, Hugo (`medium` ou `low`, détection `anonymizedIPAddress`) ; puis le résumé des détections des 7 derniers jours par type. La seconde commande écrit aussi `risques.csv` dans votre dossier personnel, hors du dépôt.

**Q5** – Hugo apparaît-il ? Si oui, avec quel niveau de risque utilisateur, alors que seule une connexion était suspecte ?

### Étape 6 – Tester, remédier, exporter (7 min)

**What If** (**Accès conditionnel** > **Stratégies** > **What If**) :

| Cas | Utilisateur | Autres champs | Attendu |
|-----|-------------|---------------|---------|
| A | `Hugo Le Gall` | **Risque de connexion** : Moyen | `CA002`, `CA006` |
| B | `Léa Corre` | **Risque utilisateur** : Élevé | `CA002`, `CA007` |

**Remédier** : **Identity Protection** > **Utilisateurs à risque** > ligne de Léa > **Réinitialiser le mot de passe** > **Réinitialiser le mot de passe**. Le portail affiche un mot de passe temporaire (à ne pas noter : Léa n'en a pas besoin pour la suite). Actualisez : **État du risque** passe à **Corrigé** et **Niveau de risque** à **Aucun**.

**Exporter** : **Détections de risque** > **Télécharger** : un fichier CSV des détections, à joindre au dossier d'incident d'Inès.

**Démonstration du formateur : Log Analytics.** Les rapports d'Identity Protection gardent 90 jours de données, le journal de connexion 30 jours. Le formateur montre **Identité** > **Surveillance et intégrité** > **Paramètres de diagnostic** (envoi des journaux vers l'espace de travail Log Analytics `law-brumea`), puis une requête KQL sur la table `AADUserRiskEvents`. Vous le ferez vous-même en bonus.

**Q6** – Quelle différence entre **Réinitialiser le mot de passe**, **Ignorer le risque de l'utilisateur** et **Confirmer la compromission de l'utilisateur** ? Dans quel cas Inès choisirait-elle **Ignorer** ?

## Questions de fin

7. Que gagne-t-on à exprimer le risque dans l'accès conditionnel plutôt que dans les anciennes stratégies d'Identity Protection ?
8. Inès veut être prévenue par courriel à chaque utilisateur à risque élevé, et garder un an d'historique pour l'assureur. Que proposez-vous ?
9. Relisez l'incident : qu'est-ce qu'Entra ID aurait fait **tout seul** si `CA007` avait été activée et que la fuite avait été détectée ?

## Fin du TP

Laissez `CA006` et `CA007` en **Rapport uniquement** (elles le restent jusqu'au TP 13). `risques.csv` est hors du dépôt, et doit le rester : il contient des noms de personnes. Supprimez le dossier Tor Browser du bureau de PC01 : il n'a plus d'usage.

```powershell
Get-MgIdentityConditionalAccessPolicy -All | Sort-Object DisplayName | Select-Object DisplayName, State
```

**Résultat attendu** : `CA001` à `CA004` en `enabled`, `CA005` à `CA007` en `enabledForReportingButNotEnforced`.

## Bonus

- **Log Analytics vous-même.** Créez l'espace de travail, s'il n'existe pas :

  ```powershell
  az login --allow-no-subscriptions
  az monitor log-analytics workspace create --resource-group rg-brumea-identites --workspace-name law-brumea --location francecentral --output table
  ```

  Puis **Identité** > **Surveillance et intégrité** > **Paramètres de diagnostic** > **+ Ajouter un paramètre de diagnostic** : nom `vers-law-brumea` ; cochez `AuditLogs`, `SignInLogs`, `NonInteractiveUserSignInLogs`, `ServicePrincipalSignInLogs`, `ProvisioningLogs`, `RiskyUsers`, `UserRiskEvents` ; **Envoyer à l'espace de travail Log Analytics** > votre abonnement > `law-brumea` > **Enregistrer**. Les premières données arrivent en 10 à 20 minutes. Dans le portail Azure, ouvrez `law-brumea` > **Journaux**, et lancez :

  ```kusto
  SigninLogs
  | where TimeGenerated > ago(1d)
  | summarize Connexions = count() by UserPrincipalName, ResultType, ConditionalAccessStatus
  | order by Connexions desc
  ```

- Activez `CA007` cinq minutes, reconfirmez la compromission de Léa, et connectez-vous en InPrivate avec son UPN et un TAP : l'écran de changement de mot de passe s'affiche-t-il ? Repassez `CA007` en **Rapport uniquement**.
- Relancez `.\scripts\exporter-politiques-ac.ps1` (TP 07) : `ac` contient maintenant aussi `CA006-…json` et `CA007-…json`.
