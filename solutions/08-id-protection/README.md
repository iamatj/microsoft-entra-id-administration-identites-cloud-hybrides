# Correction du TP 08 – Microsoft Entra ID Protection

Fichier corrigé : `solutions/08-id-protection/scripts/utilisateurs-a-risque.ps1` (à copier dans `scripts/`). Les stratégies `CA006` et `CA007` se créent dans le portail ; leur export JSON (bonus) a la même forme que ceux de `solutions/07-acces-conditionnel/ac/`, avec `signInRiskLevels: ["high","medium"]` ou `userRiskLevels: ["high"]`, `builtInControls: ["mfa"]` ou `["mfa","passwordChange"]` (opérateur `AND`) et `sessionControls.signInFrequency.frequencyInterval: "everyTime"`.

## Déroulé attendu

| Étape | Durée | État à la fin |
|-------|-------|---------------|
| 1 | 5 min | P2 vérifiée, rapports repérés |
| 2 | 8 min | une connexion de Hugo par Tor (ou passage direct à l'étape 3 si Tor est interdit) |
| 3 | 8 min | Léa à risque **élevé**, compromission confirmée |
| 4 | 9 min | `CA006` et `CA007` en rapport uniquement |
| pause | | les détections remontent |
| 5 | 8 min | `scripts/utilisateurs-a-risque.ps1` fonctionne |
| 6 | 7 min | What If OK, Léa corrigée, CSV des détections téléchargé |

## Réponses

**Q1.** Une détection **en temps réel** est calculée pendant la connexion (en quelques secondes) : elle alimente le **risque de connexion**, que l'accès conditionnel peut utiliser pour exiger une MFA ou bloquer **cette** connexion. Exemples : adresse IP anonyme, propriétés de connexion inhabituelles, pulvérisation de mots de passe (*password spray*) parfois. Une détection **hors connexion** est calculée après coup, de quelques minutes à plusieurs jours (voyage impossible, informations d'identification divulguées, renseignements sur les menaces Microsoft) : elle ne peut agir que sur les connexions **suivantes**, le plus souvent via le **risque utilisateur**.

**Q2.** Le risque de connexion est évalué **avant** la décision de l'accès conditionnel : c'est l'une de ses entrées (signaux → décision). La connexion bloquée par `CA003` a donc bien une évaluation de risque (et une ligne dans le journal de connexion, résultat `Échec`, code `53003`). La détection **Adresse IP anonyme** donne en général un risque de connexion **moyen**. Si le TAP a été accepté puis la connexion bloquée, Hugo n'a rien obtenu ; s'il n'y avait pas eu `CA003` ni `CA006` activée, il serait entré : la détection seule ne bloque rien.

**Q3.** Pour un compte synchronisé, la remédiation par changement de mot de passe (`CA007`, ou **Réinitialiser le mot de passe** par l'administrateur) suppose que le nouveau mot de passe soit écrit dans l'AD : c'est l'**écriture différée des mots de passe** (*password writeback*), non configurée dans le lab. Sur une recrue cloud, tout se passe dans Entra ID. La détection qui aurait vu la fuite toute seule : **Informations d'identification divulguées** (*leakedCredentials*). Microsoft compare les couples identifiant / mot de passe trouvés dans les fuites aux **hachages** de mots de passe qu'il connaît : il faut donc, pour les comptes synchronisés, la **synchronisation du hachage de mot de passe** (PHS, TP 04). Avec PTA ou ADFS seuls, cette détection ne fonctionne pas : c'est une bonne raison d'activer PHS même en secours.

**Q4.** Sans **Chaque fois**, une session déjà ouverte (jeton d'actualisation valable des jours) continuerait sans nouvelle vérification : la stratégie ne servirait qu'à la prochaine connexion interactive. **Chaque fois** oblige à refaire la MFA (ou le changement de mot de passe) à chaque évaluation où le risque est présent. Pour un salarié synchronisé à risque élevé, sans écriture différée : il ne peut pas changer son mot de passe dans le cloud, la stratégie ne peut pas être satisfaite, il est **bloqué** jusqu'à ce qu'un administrateur change le mot de passe dans l'AD (et que PHS le remonte, ce qui corrige le risque) ou ignore le risque. Il faut donc activer l'écriture différée (Entra Connect : **Fonctionnalités facultatives** > **Écriture différée du mot de passe** ; ou Cloud Sync) avant d'activer `CA007`. Le contrôle plus récent **Exiger la correction du risque** gère aussi les comptes sans mot de passe.

**Q5.** Si la détection est remontée, oui : une connexion à risque **non corrigée** (Hugo n'a pas fait de MFA par la suite ; le TAP compte comme méthode forte mais ne « corrige » pas un risque déjà détecté) fait monter le **risque utilisateur**, en général à **faible** ou **moyen**, selon le nombre et la gravité des détections. Le risque utilisateur est un cumul : « ce compte est probablement compromis ». S'il n'apparaît pas, la détection n'est pas encore remontée (jusqu'à plusieurs heures) ou Tor n'a pas été utilisé : regardez **Connexions à risque** à la fin de la journée.

Résultat type :

```text
=== Utilisateurs à risque : 2 ===
Utilisateur                      Niveau Etat                 Detections                      DerniereIP     Pays
-----------                      ------ ----                 ----------                      ----------     ----
l.corre@brumea01.<domaine>       high   confirmedCompromised adminConfirmedUserCompromised                  
h.legall@brumea01.<domaine>      medium atRisk               anonymizedIPAddress             185.220.101.x  DE
=== Détections des 7 derniers jours : 2 ===
```

**Q6.** **Réinitialiser le mot de passe** : l'administrateur fixe un mot de passe temporaire ; le risque passe à **Corrigé** (*remediated*) ; c'est la bonne réponse à une compromission réelle (à compléter par **Révoquer les sessions**). **Ignorer le risque de l'utilisateur** : l'administrateur estime que c'était un faux positif ; le risque passe à **Ignoré** (*dismissed*), sans rien changer au compte ; cela renseigne aussi les modèles de détection. Inès l'utilise par exemple pour un comptable qui se connectait réellement depuis l'hôtel lors d'un séminaire à l'étranger. **Confirmer la compromission** : l'administrateur affirme que le compte est compromis ; le risque passe à **élevé** immédiatement et déclenche les stratégies de risque utilisateur ; c'est ce que nous avons fait à l'étape 3.

**7.** Dans l'accès conditionnel, le risque devient une condition parmi d'autres : exclusions précises (comptes de secours, rôle de synchronisation), combinaison avec un emplacement, une application ou une plateforme, contrôles de session (fréquence de connexion), mode **Rapport uniquement** avant activation, What If, et un seul endroit à auditer et à exporter (`exporter-politiques-ac.ps1`). Les anciennes stratégies d'Identity Protection ne permettaient d'exclure que des utilisateurs et des groupes, sans rapport uniquement, et Microsoft les retire.

**8.** Les alertes : **Identity Protection** > **Notifier** > **Alertes concernant les utilisateurs à risque détectés** (courriel aux administrateurs choisis, à partir d'un niveau de risque) et **Courrier de synthèse hebdomadaire**. L'historique : un **paramètre de diagnostic** vers Log Analytics (`law-brumea`, rétention réglable jusqu'à 2 ans en interactif, 12 ans en archive), ou vers un compte de stockage pour l'archivage, ou vers Microsoft Sentinel pour la corrélation et les règles d'alerte (TP 12). Les rapports d'Identity Protection, eux, gardent 90 jours ; le journal de connexion, 30 jours avec P1/P2.

**9.** La fuite aurait donné une détection **Informations d'identification divulguées** (grâce à PHS), donc un **risque utilisateur élevé**. À la connexion suivante de Léa (ou de l'attaquant), `CA007` aurait exigé une MFA puis un changement de mot de passe : l'attaquant, sans la MFA de Léa, aurait été arrêté ; Léa, elle, aurait changé son mot de passe en libre-service, ce qui corrige le risque. Sans appel au support et sans qu'Inès ait lu le courriel de l'assureur.

## Déblocages courants

| Symptôme | Cause | Solution |
|----------|-------|----------|
| Conditions **Risque de connexion** / **Risque utilisateur** grisées | pas de licence P2 (ou pas encore attribuée) | activer l'essai P2, vérifier `LIC-Entra-P2`, recharger le portail |
| `Confirm-MgRiskyUserCompromised` : `403` | droit `IdentityRiskyUser.ReadWrite.All` absent de la session | relancer `Connect-MgGraph` du point de départ, consentir |
| `Get-MgRiskyUser -RiskyUserId` : `404` | risque pas encore enregistré | attendre une minute |
| `$Lea` vide | recrue absente, ou nom saisi sans accent | `Get-MgUser -Search '"displayName:Corre"' -ConsistencyLevel eventual` |
| Tor : téléchargement bloqué, ou « Connexion à Tor » sans fin | réseau filtré | ne pas contourner ; démonstration du formateur, What If |
| Hugo absent des rapports après la pause | délai des détections (jusqu'à plusieurs heures) | regarder plus tard dans **Connexions à risque** ; la correction montre le résultat attendu |
| `New-MgUserAuthenticationTemporaryAccessPassMethod` : méthode non activée | TAP ciblé sur un groupe au TP 06 | cibler **Tous les utilisateurs** dans la stratégie TAP |
| **Réinitialiser le mot de passe** : erreur « écriture différée » | utilisateur synchronisé (pas Léa) | c'est la Q3 ; changer le mot de passe dans l'AD |
| `az monitor log-analytics …` : groupe de ressources introuvable | `rg-brumea-identites` non créé au TP 02 | `az group create -n rg-brumea-identites -l francecentral` |
